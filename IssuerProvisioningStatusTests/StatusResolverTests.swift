//
//  StatusResolverTests.swift
//  IssuerProvisioningStatusTests
//
//  Created by Michael Wilson on 09/12/2026.
//

import Testing
import PassKit
import os

@testable import IssuerProvisioningStatus

struct StatusResolverTests {

}

// MARK: - Tests covering status result combinations
extension StatusResolverTests {

    @Test(arguments: Scenario.all)
    private func resolvesStatus(_ scenario: Scenario) throws {
        // Naming the library variable after my favourite color (as per spec).
        let blue = MockPassLibrary(
            securePasses: {
                PassFactory.create(scenario.passes)
            },
            canAddSecure: {
                scenario.remoteAccepts.contains($0)
            }
        )

        let sut = StatusResolver(passLibrary: blue)
        let result = try sut.status(for: scenario.digits)
        #expect(result == scenario.expected)
    }

    // MARK: - Passes without secure elements

    @Test
    func ignoresPassesThatAreNotSecureElementPasses() throws {
        let library = MockPassLibrary(
            securePasses: {
                [IssuerProvisioningPass(secureElementPass: nil)]
            }
        )

        let sut = StatusResolver(passLibrary: library)
        let result = try sut.status(for: ["1234"])

        let expected = StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: false)
        #expect(result == expected)
    }
}

// MARK: - Tests error handling
extension StatusResolverTests {

    @Test
    func throwsWhenPassLibraryIsNotAvailable() throws {
        // No library available: expect an error to be thrown
        let library = MockPassLibrary(
            isLibraryAvailable: false,
            securePasses: { [] }
        )
        let sut = StatusResolver(passLibrary: library)
        #expect(
            throws: StatusResolver.StatusError.passLibraryNotAvailable,
            performing: {
                try sut.status(for: ["1234"])
            }
        )
    }

    @Test(arguments: [
        [""],
        [" "],
        ["\t"],
        ["1234", ""]
    ])
    func throwsWhenInputContainsBlanks(_ lastDigits: [String]) throws {
        // Arguments which all contain an error: expect an error to be thrown
        let library = MockPassLibrary(
            securePasses: { [] }
        )
        let sut = StatusResolver(passLibrary: library)
        #expect(
            throws: StatusResolver.StatusError.lastDigitsContainsEmptyElements,
            performing: {
                try sut.status(for: lastDigits)
            }
        )
    }
}

// MARK: - Performance tests
extension StatusResolverTests {
    
    /// Test that checks that our own logic is not slow with a larger
    /// number of existing passes and cards to check.
    ///
    /// Apple have a strict deadline of 100ms for the status method
    /// to call the handler. This test ensures that our code only
    /// uses a small percentage of that time.
    @Test
    func statusOverheadIsSmallFractionOfWalletDeadline() throws {
        // Test with 200 existing passes and 20 lastDigits
        let digits = (1000..<1020).map {
            "\($0)"
        }
        let passes = (1000..<1200).map {
            PassSpec(suffix: "\($0)", id: "A\($0)", state: .activated)
        }
        let stubbedPasses = PassFactory.create(passes)

        let sut = StatusResolver(
            passLibrary: MockPassLibrary(
                securePasses: { stubbedPasses }
            )
        )

        // Run 10 times and record times
        let clock = ContinuousClock()
        var results = [StatusResolver.Status]()
        let durations = try (1...10).map { _ in
            try clock.measure {
                try results.append(sut.status(for: digits))
            }
        }

        let quickest = try #require(durations.min())
        let slowest = try #require(durations.max())

        // Our own budget is well within Apple's 100 ms: the framework
        // should use a small fraction of it; the remaining time is left
        // for PassKit and the integrator's own code.
        // 10 ms for the slowest run allows for slow CI machines.
        #expect(quickest < .milliseconds(5))
        #expect(slowest < .milliseconds(10))

        // Verify result
        let expected = StatusResolver.Status(
            passEntriesAvailable: false,
            remotePassEntriesAvailable: false
        )
        #expect(results.allSatisfy { $0 == expected })
    }

    // Checks that the call count is correct when calling
    // into PKPassLibrary
    @Test
    func checkCallCountIsCorrect() throws {

        // Test with 200 existing passes and 10 lastDigits
        let digits = (1000..<1010).map {
            "\($0)"
        }
        let passes = (1000..<1200).map {
            PassSpec(suffix: "\($0)", id: "A\($0)", state: .activated)
        }

        let stubbedCalls = OSAllocatedUnfairLock(initialState: 0)
        let canAddSecureCalls = OSAllocatedUnfairLock(initialState: 0)
        let stubbedPasses = PassFactory.create(passes)

        let testLibrary = MockPassLibrary(
            securePasses: {
                stubbedCalls.withLock { $0 += 1 }
                return stubbedPasses
            },
            canAddSecure: { _ -> Bool in
                canAddSecureCalls.withLock { $0 += 1 }
                return false
            }
        )

        let sut = StatusResolver(
            passLibrary: testLibrary
        )

        let result = try sut.status(for: digits)

        // Validate expected counts
        #expect(stubbedCalls.withLock { $0 } == 1)
        #expect(canAddSecureCalls.withLock { $0 } == 10)

        // Verify result
        let expected = StatusResolver.Status(
            passEntriesAvailable: false,
            remotePassEntriesAvailable: false
        )
        #expect(result == expected)
    }

    // Verify compliance with Wallet's 100 ms deadline using mocked
    // dependencies. A separate performance test enforces a tighter
    // budget on the framework's own processing to leave headroom
    // for PassKit and the customer's implementation.
    @Test
    func deliversDeviceAndWatchStatusWithinDeadline() throws {
        let library = MockPassLibrary(
            securePasses: {
                PassFactory.create([
                    PassSpec(suffix: "1234", id: "A0", state: .activated)
                ])
            },
            canAddSecure: { $0 == "A0" }
        )

        // Simulate the customer's implementation of status(completion:)
        func respond(completion: (PKIssuerProvisioningExtensionStatus) -> Void) throws {
            let resolver = StatusResolver(passLibrary: library)

            let lastDigits = ["1234", "56789"]
            let status = try resolver.status(for: lastDigits)

            completion(PKIssuerProvisioningExtensionStatus(
                status: status,
                requiresAuthentication: true
            ))
        }

        let clock = ContinuousClock()
        var received: PKIssuerProvisioningExtensionStatus?
        var elapsed: Duration?

        let start = clock.now
        try respond { status in
            elapsed = start.duration(to: clock.now)
            received = status
        }

        // Response must be within 100 ms. Allow 20 ms for
        // the framework's complete processing path, leaving 80 ms
        // for PassKit calls and the customer's own implementation.
        let duration = try #require(elapsed)
        #expect(duration < .milliseconds(20))

        // Verify the actual PassKit status received
        let status = try #require(received)
        #expect(status.passEntriesAvailable)
        #expect(status.remotePassEntriesAvailable)
        #expect(status.requiresAuthentication)
    }
}

// MARK: - Helpers

/// Mock implementation of the PassLibrary protocol
fileprivate final class MockPassLibrary: PassLibrary {

    /// Closure called and result returned by `secureElementPasses()`
    private let securePasses: @Sendable () -> [any Pass]

    /// Closure called and result returned by `canAddSecureElementPass()`
    private let canAddSecure: @Sendable (_ primaryAccountIdentifier: String) -> Bool

    /// Flag returned by `isPassLibraryAvailable()`
    private let isLibraryAvailable: Bool

    init(
        isLibraryAvailable: Bool = true,
        securePasses: @escaping @Sendable () -> [any Pass],
        canAddSecure: (@Sendable (_ primaryAccountIdentifier: String) -> Bool)? = nil
    ) {
        self.isLibraryAvailable = isLibraryAvailable
        self.securePasses = securePasses
        if let canAddSecure {
            self.canAddSecure = canAddSecure
        } else {
            self.canAddSecure = { _ in return false }
        }
    }

    func isPassLibraryAvailable() -> Bool {
        isLibraryAvailable
    }

    func secureElementPasses() -> [any Pass] {
        return self.securePasses()
    }

    func canAddSecureElementPass(primaryAccountIdentifier: String) -> Bool {
        return canAddSecure(primaryAccountIdentifier)
    }
}

// MARK: - Helpers for status tests

fileprivate struct PassSpec: Sendable {
    let suffix: String
    let id: String
    let state: PKSecureElementPass.PassActivationState
}

fileprivate struct Scenario: Sendable, CustomTestStringConvertible {
    let name: String
    let passes: [PassSpec]
    let digits: [String]
    let remoteAccepts: Set<String>
    let expected: StatusResolver.Status

    var testDescription: String { self.name } // CustomTestStringConvertible
}

fileprivate extension Scenario {

    /// Builds all scenarios for the test resolvesStatus.
    static let all: [Scenario] = [
        // Can add to device only
        Scenario(
            name: "No passes in Wallet: digit card can be added to device",
            passes: [],
            digits: ["1234"],
            remoteAccepts: [],
            expected: StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: false)
        ),
        Scenario(
            name: "Different card in Wallet: digit card can be added to device",
            passes: [PassSpec(suffix: "0000", id: "A0", state: .activated)],
            digits: ["1234"],
            remoteAccepts: ["A0"],
            expected: StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: false)
        ),
        Scenario(
            name: "Deactivated pass match: device only",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .deactivated)],
            digits: ["1234"],
            remoteAccepts: [],
            expected: StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: false)
        ),
        Scenario(
            name: "One card added, one new: new card can be added to device",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .activated)],
            digits: ["1234", "5678"],
            remoteAccepts: [],
            expected: StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: false)
        ),
        Scenario(
            name: "Deactivated pass match, Watch accepts: device only",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .deactivated)],
            digits: ["1234"],
            remoteAccepts: ["A0"],
            expected: StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: false)
        ),
        
        // Cannot add to device or Watch
        Scenario(
            name: "No digits: nothing to add even with a pass the Watch accepts",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .deactivated)],
            digits: [],
            remoteAccepts: ["A0"],
            expected: StatusResolver.Status(passEntriesAvailable: false, remotePassEntriesAvailable: false)
        ),
        Scenario(
            name: "Active pass match, Watch declines: nothing to add",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .activated)],
            digits: ["1234"],
            remoteAccepts: [],
            expected: StatusResolver.Status(passEntriesAvailable: false, remotePassEntriesAvailable: false)
        ),

        // Can add to Watch only
        Scenario(
            name: "Active pass match, Watch accepts: Watch only",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .activated)],
            digits: ["1234"],
            remoteAccepts: ["A0"],
            expected: StatusResolver.Status(passEntriesAvailable: false, remotePassEntriesAvailable: true)
        ),
        Scenario(
            name: "Suspended pass match, Watch accepts: treated as present, Watch only",
            passes: [PassSpec(suffix: "1234", id: "A0", state: .suspended)],
            digits: ["1234"],
            remoteAccepts: ["A0"],
            expected: StatusResolver.Status(passEntriesAvailable: false, remotePassEntriesAvailable: true)
        ),

        // Can add to both device and Watch
        Scenario(
            name: "Active and deactivated pass match: device and Watch",
            passes: [
                PassSpec(suffix: "1234", id: "A0", state: .activated),
                PassSpec(suffix: "1234", id: "A1", state: .deactivated)
            ],
            digits: ["1234"],
            remoteAccepts: ["A0", "A1"],
            expected: StatusResolver.Status(passEntriesAvailable: true, remotePassEntriesAvailable: true)
        ),
    ]
}

/// Helper to create a Pass from a PassSpec
fileprivate struct PassFactory {

    static func create(_ vals: [PassSpec]) -> [IssuerProvisioningPass] {
        return vals.map {
            IssuerProvisioningPass(
                secureElementPass: IssuerProvisioningSecureElementPass(
                    primaryAccountNumberSuffix: $0.suffix,
                    primaryAccountIdentifier: $0.id,
                    passActivationState: $0.state
                )
            )
        }
    }
}
