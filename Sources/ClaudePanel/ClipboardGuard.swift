import AppKit
import SwiftTerm

/// SwiftTerm answers OSC 52 queries, so any text printed in a tab could read the clipboard, and its own
/// `clipboardRead` cannot be overridden. Everything else goes on to the view, methods with a default included:
/// one left out here would silently stop working.
@MainActor
final class ClipboardGuard: TerminalViewDelegate {
    private unowned let view: any TerminalViewDelegate

    init(view: any TerminalViewDelegate) {
        self.view = view
    }

    func clipboardRead(source: TerminalView) -> Data? { nil }

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        view.sizeChanged(source: source, newCols: newCols, newRows: newRows)
    }
    func setTerminalTitle(source: TerminalView, title: String) { view.setTerminalTitle(source: source, title: title) }
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {
        view.hostCurrentDirectoryUpdate(source: source, directory: directory)
    }
    func send(source: TerminalView, data: ArraySlice<UInt8>) { view.send(source: source, data: data) }
    func scrolled(source: TerminalView, position: Double) { view.scrolled(source: source, position: position) }
    func requestOpenLink(source: TerminalView, request: TerminalLinkRequest) {
        view.requestOpenLink(source: source, request: request)
    }
    func bell(source: TerminalView) { view.bell(source: source) }
    func bell(source: TerminalView, style: BellStyle) { view.bell(source: source, style: style) }
    func clipboardCopy(source: TerminalView, content: Data) { view.clipboardCopy(source: source, content: content) }
    func kittyClipboardCapabilities(source: TerminalView) -> KittyClipboardCapabilities {
        view.kittyClipboardCapabilities(source: source)
    }
    func kittyClipboardAvailableMimeTypes(source: TerminalView, location: KittyClipboardLocation) -> [String]? {
        view.kittyClipboardAvailableMimeTypes(source: source, location: location)
    }
    func kittyClipboardRead(
        source: TerminalView, location: KittyClipboardLocation, mimeType: String
    ) -> KittyClipboardReadResult? {
        view.kittyClipboardRead(source: source, location: location, mimeType: mimeType)
    }
    func kittyClipboardWrite(
        source: TerminalView, location: KittyClipboardLocation, content: KittyClipboardWriteContent
    ) -> KittyClipboardWriteResult {
        view.kittyClipboardWrite(source: source, location: location, content: content)
    }
    func kittyClipboardRequestPermission(
        source: TerminalView, request: KittyClipboardPermissionRequest
    ) -> KittyClipboardPermissionResult {
        view.kittyClipboardRequestPermission(source: source, request: request)
    }
    func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) { view.iTermContent(source: source, content: content) }
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {
        view.rangeChanged(source: source, startY: startY, endY: endY)
    }
    func programStatusChanged(source: TerminalView, records: [TerminalProgramStatus]) {
        view.programStatusChanged(source: source, records: records)
    }
    func selectionFinished(source: TerminalView) { view.selectionFinished(source: source) }
    func progressReport(source: TerminalView, report: Terminal.ProgressReport) {
        view.progressReport(source: source, report: report)
    }
    func notification(source: TerminalView, title: String, body: String) {
        view.notification(source: source, title: title, body: body)
    }
}
