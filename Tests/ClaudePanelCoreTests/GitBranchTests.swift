import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct GitBranchTests {
    @Test func branchOfAFolderInsideARepository() throws {
        let home = try TempHome()
        try home.write("ref: refs/heads/feature/login\n", to: "repo/.git/HEAD")
        try FileManager.default.createDirectory(at: home.url.appending(path: "repo/src/app"), withIntermediateDirectories: true)
        #expect(gitBranch(in: home.url.appending(path: "repo").path) == "feature/login")
        #expect(gitBranch(in: home.url.appending(path: "repo/src/app").path) == "feature/login")
    }

    @Test func worktreeFollowsItsGitFile() throws {
        let home = try TempHome()
        try home.write("ref: refs/heads/main\n", to: "repo/.git/HEAD")
        try home.write("ref: refs/heads/fix-crash\n", to: "repo/.git/worktrees/wt/HEAD")
        try home.write("gitdir: ../repo/.git/worktrees/wt\n", to: "wt/.git")
        try home.write("gitdir: \(home.url.path)/repo/.git/worktrees/wt\n", to: "abs/.git")
        #expect(gitBranch(in: home.url.appending(path: "wt").path) == "fix-crash")
        #expect(gitBranch(in: home.url.appending(path: "abs").path) == "fix-crash")
    }

    @Test func detachedHeadShowsShortHash() {
        #expect(branchName(head: "62a90ca1b2c3d4e5f60718293a4b5c6d7e8f9012\n") == "62a90ca")
        #expect(branchName(head: "garbage") == nil)
        #expect(branchName(head: "ref: \n") == nil)
    }

    @Test func folderOutsideGitHasNoBranch() throws {
        let home = try TempHome()
        try FileManager.default.createDirectory(at: home.url.appending(path: "plain"), withIntermediateDirectories: true)
        #expect(gitBranch(in: home.url.appending(path: "plain").path) == nil)
        #expect(gitBranch(in: home.url.appending(path: "missing").path) == nil)
    }
}

@Suite struct CurrentDirectoryTests {
    @Test func readsOwnFolder() {
        let own = SystemProcessReader().currentDirectory(pid: getpid())
        #expect(own.map { URL(filePath: $0).resolvingSymlinksInPath().path }
            == URL(filePath: FileManager.default.currentDirectoryPath).resolvingSymlinksInPath().path)
        #expect(SystemProcessReader().currentDirectory(pid: -1) == nil)
    }
}
