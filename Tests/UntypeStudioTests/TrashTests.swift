import Foundation
import Testing
@testable import UntypeStudioKit

/// Moving items to the Trash (2026-12-15). The refusal the helper works
/// around — an item in iCloud Drive that another app wrote — needs an
/// app's own identity and iCloud Drive, so it is checked by hand
/// (`Issues - Pending Items.md`); here: the ordinary path and the parts.
@Suite("Moving to the Trash")
struct TrashTests {

    @Test("an item goes to the Trash and the place it went is returned")
    func moves() throws {
        let dir = StudioFixtures.tempDir("trash-move")
        let file = dir.appendingPathComponent("a.txt")
        StudioFixtures.touch(file, "x")
        let trashed = try Trash.move(file)
        defer { try? FileManager.default.removeItem(at: trashed) }
        #expect(!FileManager.default.fileExists(atPath: file.path))
        #expect(FileManager.default.fileExists(atPath: trashed.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).isEmpty, "no hidden leftovers")
    }

    @Test("only a lack of permission counts as a refusal; a missing item is thrown as it is")
    func refusal() {
        #expect(Trash.isPermissionRefusal(CocoaError(.fileWriteNoPermission)))
        #expect(Trash.isPermissionRefusal(CocoaError(.fileReadNoPermission)))
        #expect(!Trash.isPermissionRefusal(CocoaError(.fileNoSuchFile)))
        #expect(!Trash.isPermissionRefusal(POSIXError(.EPERM)))
        let missing = StudioFixtures.tempDir("trash-missing").appendingPathComponent("nope.txt")
        #expect(throws: (any Error).self) { try Trash.move(missing) }
    }

    @Test("moved into the Trash folder directly, two items of one name both stay")
    func direct() throws {
        let dir = StudioFixtures.tempDir("trash-direct")
        let name = "untype-trash-test-\(UUID().uuidString).txt"
        let file = dir.appendingPathComponent(name)
        StudioFixtures.touch(file, "one")
        let first = try Trash.intoTrashFolder(file, .default)
        StudioFixtures.touch(file, "two")
        let second = try Trash.intoTrashFolder(file, .default)
        defer { for u in [first, second] { try? FileManager.default.removeItem(at: u) } }
        #expect(first.lastPathComponent == name)
        #expect(second.lastPathComponent == name.replacingOccurrences(of: ".txt", with: " 2.txt"))
        #expect(try String(contentsOf: first, encoding: .utf8) == "one")
        #expect(try String(contentsOf: second, encoding: .utf8) == "two")
    }
}
