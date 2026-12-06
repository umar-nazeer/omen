import XCTest
@testable import Omen

final class MemoryCredentials: CredentialStorage {
    var data: Data?
    func read() throws -> Data? { data }
    func write(_ data: Data) throws { self.data = data }
    func delete() throws { data = nil }
}

final class PasswordAndStorageTests: XCTestCase {
    private func files(_ baseline: Baseline, _ policy: ProtectionPolicy) throws -> [String: Data] {
        try RulePlanner.encodedPlan(baseline: baseline, policy: policy, searchRules: [], shards: 2)
    }
    private func temporaryRoot() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }

    func testPBKDF2SHA256KnownVector() throws {
        let result = try PasswordVault.derive("password", salt: Data("salt".utf8), rounds: 1)
        XCTAssertEqual(result.map { String(format: "%02x", $0) }.joined(), "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")
    }
    func testTrustedPasswordAndPersistentLockout() async throws {
        let storage = MemoryCredentials()
        let vault = PasswordVault(storage: storage, rounds: 100_000)
        let password = "trusted-person-secret-123"
        try await vault.createPassword(password, initialized: false)
        XCTAssertFalse(String(decoding: storage.data!, as: UTF8.self).contains(password))
        do { try await vault.createPassword("another-long-password", initialized: false); XCTFail("Password replaced") } catch {}
        let now = Date()
        for _ in 0..<5 {
            do { try await vault.verifyPassword("wrong", now: now); XCTFail("Incorrect password accepted") } catch {}
        }
        let reopened = PasswordVault(storage: storage, rounds: 100_000)
        do { try await reopened.verifyPassword(password, now: now); XCTFail("Lockout lost") } catch {}
        try await reopened.verifyPassword(password, now: now.addingTimeInterval(31))
    }
    func testPasswordChangeNeedsOldPassword() async throws {
        let vault = PasswordVault(storage: MemoryCredentials(), rounds: 100_000)
        try await vault.createPassword("first-trusted-password", initialized: false)
        do { try await vault.changePassword(old: "not-the-password", new: "second-trusted-password"); XCTFail("Changed without old password") } catch {}
        do { try await vault.changePassword(old: "first-trusted-password", new: "short"); XCTFail("Weak password accepted") } catch {}
        try await vault.changePassword(old: "first-trusted-password", new: "second-trusted-password")
        do { try await vault.verifyPassword("first-trusted-password"); XCTFail("Old password still valid") } catch {}
        try await vault.verifyPassword("second-trusted-password")
    }
    func testResetNeedsWaitingPeriodAndIsCancelledByCorrectPassword() async throws {
        let vault = PasswordVault(storage: MemoryCredentials(), rounds: 100_000)
        let now = Date()
        try await vault.createPassword("first-trusted-password", initialized: false)
        do { try await vault.completeReset(newPassword: "second-trusted-password", now: now); XCTFail("Reset without request") } catch {}
        let possible = try await vault.requestReset(now: now)
        XCTAssertEqual(possible.timeIntervalSince(now), PasswordVault.resetDelay, accuracy: 1)
        // A second request does not restart or shorten the waiting period.
        let again = try await vault.requestReset(now: now.addingTimeInterval(3600))
        XCTAssertEqual(again.timeIntervalSince(now), PasswordVault.resetDelay, accuracy: 1)
        do { try await vault.completeReset(newPassword: "second-trusted-password", now: now.addingTimeInterval(PasswordVault.resetDelay - 60)); XCTFail("Reset before the waiting period ended") } catch {}
        // The correct password cancels the request.
        try await vault.verifyPassword("first-trusted-password", now: now)
        let cancelled = try await vault.resetPossibleAt()
        XCTAssertNil(cancelled)
        _ = try await vault.requestReset(now: now)
        try await vault.completeReset(newPassword: "second-trusted-password", now: now.addingTimeInterval(PasswordVault.resetDelay + 1))
        try await vault.verifyPassword("second-trusted-password", now: now)
        let cleared = try await vault.resetPossibleAt()
        XCTAssertNil(cleared)
    }
    func testStagingDoesNotReplaceCommittedPersonalSettings() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try StateRepository(root: root)
        let baseline = Baseline(domains: ["example.com"], retrievedAt: Date(timeIntervalSince1970: 0), sourceVersion: "test", sourceSHA256: "test")
        var policy = ProtectionPolicy(); policy.manualDomains = ["personal.com"]; policy.adminInitialized = true
        let old = SavedState(policy: policy, baseline: baseline)
        try repo.commit(repo.stage(old, rules: files(baseline, policy)))
        var new = old; new.baseline.domains = ["new.com"]
        _ = try repo.stage(new, rules: files(new.baseline, new.policy))
        XCTAssertTrue(repo.hasPending())
        XCTAssertEqual(try repo.load()?.state, old)
        try repo.discardPending()
        XCTAssertFalse(repo.hasPending())
        XCTAssertEqual(try repo.load()?.state.policy.manualDomains, ["personal.com"])
    }
    func testOnlyChangedRuleFilesGetNewChecksums() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try StateRepository(root: root)
        let baseline = Baseline(domains: ["a.com", "b.com", "c.com", "d.com"], retrievedAt: Date(timeIntervalSince1970: 0), sourceVersion: "test", sourceSHA256: "test")
        var policy = ProtectionPolicy(); policy.adminInitialized = true
        let first = try repo.stage(SavedState(policy: policy, baseline: baseline), rules: files(baseline, policy))
        try repo.commit(first)
        policy.manualDomains = ["personal.com"]
        let second = try repo.stage(SavedState(policy: policy, baseline: baseline), rules: files(baseline, policy))
        // Adding a personal domain leaves the baseline extensions untouched.
        XCTAssertEqual(first.files["1"], second.files["1"])
        XCTAssertEqual(first.files["2"], second.files["2"])
        XCTAssertNotEqual(first.files["personal"], second.files["personal"])
        try repo.commit(second)
        let blobs = try FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("blobs").path)
        XCTAssertEqual(Set(blobs), Set(second.files.values.map { $0 + ".json" }))
        XCTAssertEqual(try repo.load()?.pointer, second)
    }
    func testDamagedRulesAreNotSilentlyReset() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try StateRepository(root: root)
        let baseline = Baseline(domains: ["example.com"], retrievedAt: Date(timeIntervalSince1970: 0), sourceVersion: "test", sourceSHA256: "test")
        let state = SavedState(policy: ProtectionPolicy(), baseline: baseline)
        let pointer = try repo.stage(state, rules: files(baseline, state.policy)); try repo.commit(pointer)
        let hash = try XCTUnwrap(pointer.files["1"])
        try Data("corrupt".utf8).write(to: root.appendingPathComponent("blobs").appendingPathComponent(hash + ".json"))
        XCTAssertThrowsError(try repo.load())
    }
    func testEarlierSingleFileStateIsLoadedForMigration() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let repo = try StateRepository(root: root)
        let generation = UUID().uuidString
        let folder = root.appendingPathComponent(generation)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = #"{"schema":1,"policy":{"paused":false,"manualDomains":["personal.com"],"adminInitialized":true},"baseline":{"domains":["example.com"],"retrievedAt":"2026-10-31T12:42:25Z","sourceVersion":"test","sourceSHA256":"test","retainedDomains":[]}}"#
        try Data(state.utf8).write(to: folder.appendingPathComponent("state.json"))
        try Data(#"{"generation":"\#(generation)","ruleHash":"abc"}"#.utf8).write(to: root.appendingPathComponent("active.json"))
        let loaded = try XCTUnwrap(try repo.load())
        XCTAssertNil(loaded.pointer)
        XCTAssertEqual(loaded.state.policy.manualDomains, ["personal.com"])
        XCTAssertTrue(loaded.state.policy.preventAppRemoval)
    }
    func testJournalRecordsOnlyTransitions() {
        let root = temporaryRoot()
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let journal = Journal(root: root)
        journal.observe("safari.1", value: false, lost: "lost", restored: "restored")
        XCTAssertTrue(journal.file.events.isEmpty)
        journal.observe("safari.1", value: true, lost: "lost", restored: "restored")
        journal.observe("safari.1", value: true, lost: "lost", restored: "restored")
        journal.observe("safari.1", value: false, lost: "lost", restored: "restored")
        XCTAssertEqual(journal.file.events.map(\.text), ["lost", "restored"])
        XCTAssertEqual(journal.file.events.first?.level, .warning)
        XCTAssertEqual(Journal(root: root).file.events.count, 2)
    }
}
