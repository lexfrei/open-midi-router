import AppKit
import RouterCore
import XCTest

@testable import MIDIRouterApp

@MainActor
final class BluetoothWindowTests: XCTestCase {
    private final class StubWindow: NSWindow {
        var open = false
        var minimized = false
        override var isVisible: Bool { open }
        override var isMiniaturized: Bool { minimized }
    }

    private final class StubController: NSWindowController {
        var shown = 0
        override func showWindow(_ sender: Any?) {
            shown += 1
            (window as? StubWindow)?.open = true
        }
    }

    private func makeState() -> (AppState, () -> [StubController]) {
        let state = AppState(initial: Session(), startEngine: false, persist: false)
        var made: [StubController] = []
        state.makeBluetoothWindow = {
            let controller = StubController(window: StubWindow())
            made.append(controller)
            return controller
        }
        return (state, { made })
    }

    func testOpenWindowIsReusedInsteadOfDuplicated() {
        let (state, made) = makeState()
        state.openBluetooth()
        state.openBluetooth()
        XCTAssertEqual(made().count, 1)
        XCTAssertEqual(made().first?.shown, 2)
    }

    func testMinimizedWindowIsReused() {
        let (state, made) = makeState()
        state.openBluetooth()
        (made()[0].window as? StubWindow)?.open = false
        (made()[0].window as? StubWindow)?.minimized = true
        state.openBluetooth()
        XCTAssertEqual(made().count, 1)
    }

    func testClosedWindowIsReplacedWithFreshController() {
        let (state, made) = makeState()
        state.openBluetooth()
        (made()[0].window as? StubWindow)?.open = false
        state.openBluetooth()
        XCTAssertEqual(made().count, 2)
        XCTAssertEqual(made()[1].shown, 1)
    }
}
