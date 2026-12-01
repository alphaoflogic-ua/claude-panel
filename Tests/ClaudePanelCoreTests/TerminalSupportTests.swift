import Foundation
import Testing
@testable import ClaudePanelCore

@Suite struct TerminalSupportTests {
    @Test func shellEnvironmentIsAnAllowlist() {
        let env = shellEnvironment(from: [
            "HOME": "/Users/x", "USER": "x", "SHELL": "/bin/zsh", "PATH": "/weird", "SSH_AUTH_SOCK": "/s",
            "CLAUDECODE": "1", "CLAUDE_CONFIG_DIR": "/p", "CLAUDE_CODE_MESSAGING_TOKEN": "t", "ANTHROPIC_API_KEY": "k",
        ])
        #expect(env["HOME"] == "/Users/x" && env["SSH_AUTH_SOCK"] == "/s")
        #expect(env["PATH"] == "/usr/bin:/bin:/usr/sbin:/sbin")
        #expect(env["TERM"] == "xterm-256color" && env["COLORTERM"] == "truecolor" && env["LANG"] == "en_US.UTF-8")
        #expect(env.keys.allSatisfy { !$0.hasPrefix("CLAUDE") && !$0.hasPrefix("ANTHROPIC") })
    }

    @Test func readsGhosttyLook() throws {
        let home = try TempHome()
        try home.write("""
        # comment
        font-family = JetBrains Mono
        font-size = 14
        theme = Monokai Classic
        background = #232529
        background-opacity = 0.9
        copy-on-select = clipboard
        """, to: "config")
        try home.write("palette = 0=#272822\npalette = 15=#fdfff1\nbackground = #000000\nforeground = #fdfff1\n", to: "themes/Monokai Classic")
        let look = GhosttyLook.load(config: home.url.appending(path: "config"), themes: home.url.appending(path: "themes"))
        #expect(look.opacity == 0.9 && look.copyOnSelect)
        #expect(look.fontFamily == "JetBrains Mono" && look.fontSize == 14)
        #expect(look.dark.background == RGB(red: 0x23, green: 0x25, blue: 0x29))
        #expect(look.dark.foreground == RGB(red: 0xFD, green: 0xFF, blue: 0xF1))
        #expect(look.dark.palette == [0: RGB(red: 0x27, green: 0x28, blue: 0x22), 15: RGB(red: 0xFD, green: 0xFF, blue: 0xF1)])
    }

    @Test func lightColorsComeFromTheBundledThemeWithoutTheDarkOverrides() throws {
        let home = try TempHome()
        try home.write("theme = Monokai Classic\nbackground = #232529\nforeground = #bcbdc0\n", to: "config")
        try home.write("palette = 0=#272822\n", to: "themes/Monokai Classic")
        try home.write("palette = 0=#faf4f2\nbackground = #faf4f2\nforeground = #29242a\n", to: "themes/Monokai Pro Light")
        let look = GhosttyLook.load(config: home.url.appending(path: "config"), themes: home.url.appending(path: "themes"))
        #expect(look.light.background == RGB(red: 0xFA, green: 0xF4, blue: 0xF2))
        #expect(look.light.foreground == RGB(red: 0x29, green: 0x24, blue: 0x2A))
        #expect(look.light.palette == [0: RGB(red: 0xFA, green: 0xF4, blue: 0xF2)])
        #expect(look.dark.background == RGB(red: 0x23, green: 0x25, blue: 0x29))
        #expect(look.dark.palette == [0: RGB(red: 0x27, green: 0x28, blue: 0x22)])
    }

    @Test(arguments: ["light:Day,dark:Night", "dark: Night, light: Day"])
    func readsAThemePair(_ theme: String) throws {
        let home = try TempHome()
        try home.write("theme = \(theme)\n", to: "config")
        try home.write("background = #ffffff\n", to: "themes/Day")
        try home.write("background = #000000\n", to: "themes/Night")
        let look = GhosttyLook.load(config: home.url.appending(path: "config"), themes: home.url.appending(path: "themes"))
        #expect(look.light.background == RGB(red: 255, green: 255, blue: 255))
        #expect(look.dark.background == RGB(red: 0, green: 0, blue: 0))
    }

    @Test func withoutALightThemeTheDarkColorsStay() throws {
        let home = try TempHome()
        try home.write("background = #232529\n", to: "config")
        let look = GhosttyLook.load(config: home.url.appending(path: "config"), themes: home.url)
        #expect(look.light == look.dark && look.light.background == RGB(red: 0x23, green: 0x25, blue: 0x29))
    }

    @Test func badLookIsIgnored() throws {
        let home = try TempHome()
        try home.write("font-size = big\nbackground-opacity = 7\ncopy-on-select = false\nbackground = nope\ntheme = ../../etc/passwd\npalette = 99=#000000\n", to: "config")
        #expect(GhosttyLook.load(config: home.url.appending(path: "config"), themes: home.url) == GhosttyLook())
        #expect(GhosttyLook.load(config: home.url.appending(path: "none"), themes: home.url) == GhosttyLook())
    }
}
