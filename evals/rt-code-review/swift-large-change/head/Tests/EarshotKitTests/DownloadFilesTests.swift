import Foundation
import Testing
@testable import EarshotKit

struct DownloadFilesTests {
    let root = Sample.temporaryDirectory()

    private func stagedFile(_ text: String) throws -> URL {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let url = root.appending(component: UUID().uuidString)
        try Data(text.utf8).write(to: url)
        return url
    }

    @Test func fileNameKeepsOnlySafeCharacters() {
        var episode = Sample.episode(1)
        episode.id = Episode.ID("https://example.com/ep/1?x=../../y")
        let name = DownloadFiles.fileName(for: episode)

        #expect(!name.contains("/"))
        #expect(!name.contains(".."))
        #expect(name.hasSuffix(".mp3"))
    }

    @Test func idsThatCleanToTheSameTextGetDifferentNames() {
        var first = Sample.episode(1)
        first.id = Episode.ID("a/b")
        var second = Sample.episode(1)
        second.id = Episode.ID("a:b")

        #expect(DownloadFiles.fileName(for: first) != DownloadFiles.fileName(for: second))
    }

    @Test func moveInReplacesAFileWithTheSameName() async throws {
        let files = DownloadFiles(directory: root.appending(component: "downloads"))
        try await files.moveIn(try stagedFile("old"), as: "a.mp3")
        try await files.moveIn(try stagedFile("new"), as: "a.mp3")

        let data = try Data(contentsOf: files.url(for: "a.mp3"))
        #expect(String(decoding: data, as: UTF8.self) == "new")
    }

    @Test func removeSkipsFilesThatAreGone() async throws {
        let files = DownloadFiles(directory: root.appending(component: "downloads"))
        try await files.moveIn(try stagedFile("x"), as: "a.mp3")

        await files.remove(["a.mp3", "missing.mp3"])

        #expect(!FileManager.default.fileExists(atPath: files.url(for: "a.mp3").path))
    }

    @Test func totalByteCountAddsTheFiles() async throws {
        let files = DownloadFiles(directory: root.appending(component: "downloads"))
        try await files.moveIn(try stagedFile("12345"), as: "a.mp3")
        try await files.moveIn(try stagedFile("123"), as: "b.mp3")

        #expect(await files.totalByteCount() == 8)
    }
}
