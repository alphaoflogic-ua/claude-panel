import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct ProjectsTests {
    let home: TempHome
    var root: URL { home.url.appending(path: "work") }

    init() throws { home = try TempHome() }

    func folder(_ path: String) throws {
        try FileManager.default.createDirectory(at: home.url.appending(path: path), withIntermediateDirectories: true)
    }

    @Test func findsReposInsideContainersAndPlainFolders() throws {
        try folder("work/app/.git")
        try folder("work/app/sub/.git")
        try folder("work/group/one/.git")
        try home.write("gitdir: x", to: "work/group/wt/.git")
        try folder("work/group/notes")
        try folder("work/plain/src")
        try folder("work/.hidden/.git")
        try folder("work/node_modules/x/.git")
        try home.write("x", to: "work/file.txt")
        let projects = discoverProjects(roots: [root])
        #expect(projects.map(\.name) == ["app", "group/one", "group/wt", "plain"])
        #expect(projects.first?.path == root.path + "/app")
    }

    @Test func rootThatIsARepoIsTheProject() throws {
        try folder("work/.git")
        try folder("work/src")
        #expect(discoverProjects(roots: [root]).map(\.path) == [root.path])
    }

    @Test func missingRootAndOverlapsAreHarmless() throws {
        try folder("work/app/.git")
        let projects = discoverProjects(roots: [root, home.url.appending(path: "none"), root])
        #expect(projects.map(\.name) == ["app"])
        #expect(discoverProjects(roots: [root]).map(\.id) == projects.map(\.id))
    }

    @Test func savedBookmarksWinAndHiddenAreLeftOut() throws {
        try folder("work/a/.git")
        try folder("work/b/.git")
        var config = PanelConfig()
        config.bookmarks = [Bookmark(id: UUID(), name: "Mine", path: root.path + "/a")]
        config.hiddenProjects = [root.path + "/b"]
        #expect(mergedBookmarks(config: config, projects: discoverProjects(roots: [root])).map(\.name) == ["Mine"])
    }
}
