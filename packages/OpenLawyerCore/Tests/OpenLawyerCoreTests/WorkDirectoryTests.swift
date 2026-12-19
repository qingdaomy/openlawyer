import XCTest
@testable import OpenLawyerCore

final class WorkDirectoryTests: XCTestCase {
    private func makeTempRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ol-workdir-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("文档导出"), withIntermediateDirectories: true)
        try Data("pdf".utf8).write(to: root.appendingPathComponent("文档导出/测试.pdf"))
        try Data("hello".utf8).write(to: root.appendingPathComponent("notes.txt"))
        try Data("secret".utf8).write(to: root.appendingPathComponent(".hidden"))
        try FileManager.default.createDirectory(at: root.appendingPathComponent("工作文档的历史记录"), withIntermediateDirectories: true)
        try Data("snapshot".utf8).write(to: root.appendingPathComponent("工作文档的历史记录/old.bin"))
        return root
    }

    func testListingRootHidesInternalAndHiddenItemsAndSortsFoldersFirst() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let listing = try WorkDirectoryStore.listing(root: root, path: "")
        XCTAssertEqual(listing.path, "")
        XCTAssertEqual(listing.entries.map(\.name), ["文档导出", "notes.txt"])
        XCTAssertTrue(listing.entries[0].isDirectory)
        XCTAssertEqual(listing.entries[1].mimeType, "text/plain")
        XCTAssertEqual(listing.entries[1].relativePath, "notes.txt")
    }

    func testListingSubdirectoryAndDownload() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let listing = try WorkDirectoryStore.listing(root: root, path: "文档导出")
        XCTAssertEqual(listing.path, "文档导出")
        XCTAssertEqual(listing.entries.map(\.relativePath), ["文档导出/测试.pdf"])
        let file = try WorkDirectoryStore.download(root: root, path: "文档导出/测试.pdf")
        XCTAssertEqual(file.fileName, "测试.pdf")
        XCTAssertEqual(file.mimeType, "application/pdf")
        XCTAssertEqual(String(data: file.data, encoding: .utf8), "pdf")
    }

    func testTraversalAndDirectoryDownloadAreRejected() throws {
        let root = try makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertThrowsError(try WorkDirectoryStore.listing(root: root, path: "../"))
        XCTAssertThrowsError(try WorkDirectoryStore.listing(root: root, path: "文档导出/../../"))
        XCTAssertThrowsError(try WorkDirectoryStore.download(root: root, path: "../etc/passwd"))
        XCTAssertThrowsError(try WorkDirectoryStore.download(root: root, path: "文档导出"))
        XCTAssertThrowsError(try WorkDirectoryStore.download(root: root, path: ""))
        XCTAssertThrowsError(try WorkDirectoryStore.download(root: root, path: "missing.pdf"))
        XCTAssertNil(WorkDirectoryStore.safeURL(root: root, relativePath: "/etc/passwd"))
    }
}
