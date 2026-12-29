// UntypeStudioKit/Library/Trash.swift — 2026-12-15.
//
// Moving a file or folder to the Trash, also when the library lives in
// iCloud Drive.
//
// `FileManager.trashItem` refuses an item in iCloud Drive that this app
// did not put where it is — a recording written by the recorder — with
// "couldn't be moved to the trash because you don't have permission to
// access it" (NSFileWriteNoPermissionError), although the app may rename,
// rewrite, move and delete the same item. Observed on macOS 27 with the
// recordings folder linked into iCloud Drive; items the app itself wrote
// or renamed are accepted.
//
// So, when the system refuses for lack of permission:
//   1. the item is renamed away and back, which makes it one this app
//      placed, and `trashItem` is asked again (Finder's Put Back works);
//   2. if that is refused as well, the item is moved into the Trash
//      folder that belongs to its location (no Put Back).
// Any other failure, and a failure of both, is thrown as the system
// reported it first; what each step answered goes to the log
// (subsystem com.giorgosmarinos.untype-studio, category trash).

import Foundation
import os

public enum Trash {

    /// Move `url` to the Trash. Returns where it went.
    @discardableResult
    public static func move(_ url: URL, fileManager fm: FileManager = .default) throws -> URL {
        do {
            return try system(url, fm)
        } catch where isPermissionRefusal(error) {
            let name = url.lastPathComponent
            log.notice("trash refused \(name, privacy: .public): \(String(describing: error), privacy: .public)")
            do {
                let placed = try afterPlacing(url, fm)
                log.notice("trash accepted \(name, privacy: .public) after renaming it away and back")
                return placed
            } catch let second {
                log.error("trash after rename failed \(name, privacy: .public): \(String(describing: second), privacy: .public)")
            }
            do {
                let moved = try intoTrashFolder(url, fm)
                log.notice("moved \(name, privacy: .public) into the Trash folder directly")
                return moved
            } catch let third {
                log.error("move into the Trash folder failed \(name, privacy: .public): \(String(describing: third), privacy: .public)")
            }
            throw error
        }
    }

    private static let log = Logger(subsystem: "com.giorgosmarinos.untype-studio", category: "trash")

    /// The system refused for lack of permission (not: missing item,
    /// no Trash on the volume, …).
    static func isPermissionRefusal(_ error: Error) -> Bool {
        let e = error as NSError
        guard e.domain == NSCocoaErrorDomain else { return false }
        return e.code == NSFileWriteNoPermissionError || e.code == NSFileReadNoPermissionError
    }

    private static func system(_ url: URL, _ fm: FileManager) throws -> URL {
        var out: NSURL?
        try fm.trashItem(at: url, resultingItemURL: &out)
        return (out as URL?) ?? url
    }

    /// Rename `url` away and back, then ask the system again.
    private static func afterPlacing(_ url: URL, _ fm: FileManager) throws -> URL {
        let away = url.deletingLastPathComponent()
            .appendingPathComponent(".trashing-\(UUID().uuidString)-\(url.lastPathComponent)")
        try fm.moveItem(at: url, to: away)
        do {
            try fm.moveItem(at: away, to: url)
        } catch {
            // Never leave the item under the hidden name.
            try? fm.moveItem(at: away, to: url)
            throw error
        }
        return try system(url, fm)
    }

    /// Move `url` into the Trash folder of its location, under a name
    /// that is free there.
    static func intoTrashFolder(_ url: URL, _ fm: FileManager) throws -> URL {
        let trash = try fm.url(for: .trashDirectory, in: .userDomainMask, appropriateFor: url, create: false)
        let ext = url.pathExtension, base = url.deletingPathExtension().lastPathComponent
        var dest = trash.appendingPathComponent(url.lastPathComponent)
        var n = 2
        while fm.fileExists(atPath: dest.path) {
            dest = trash.appendingPathComponent(ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)")
            n += 1
        }
        try fm.moveItem(at: url, to: dest)
        return dest
    }
}
