import Foundation
import XCTest

@testable import MIDIRouterApp

final class CableLabelTests: XCTestCase {
    private let first = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private let second = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    private func cable(through point: CGPoint) -> CableCurve {
        CableCurve(start: CGPoint(x: point.x - 300, y: point.y), end: CGPoint(x: point.x + 300, y: point.y))
    }

    func testWireHitRegionFollowsCurveRatherThanItsBoundingBox() {
        let curve = CableCurve(start: CGPoint(x: 100, y: 80), end: CGPoint(x: 900, y: 280))
        XCTAssertTrue(curve.contains(curve.midpoint))
        XCTAssertTrue(curve.contains(CGPoint(x: 500, y: 185)))
        XCTAssertFalse(curve.contains(CGPoint(x: 500, y: 230)))
        XCTAssertFalse(curve.contains(CGPoint(x: 100, y: 280)))
    }

    func testUnobstructedLabelStaysAtCurveMidpoint() throws {
        let curve = CableCurve(start: CGPoint(x: 100, y: 80), end: CGPoint(x: 900, y: 280))
        XCTAssertEqual(curve.point(at: 0), curve.start)
        XCTAssertEqual(curve.point(at: 1), curve.end)
        XCTAssertEqual(curve.midpoint, CGPoint(x: 500, y: 180))
        let label = CableLabel(id: first, curve: curve, size: CGSize(width: 70, height: 28))
        let placement = try XCTUnwrap(CableLabelLayout.place([label])[first])
        XCTAssertEqual(placement.center, curve.midpoint)
        XCTAssertFalse(placement.displaced)
    }

    func testUnrelatedLabelsDoNotMoveAndRouteOrderDoesNotMatter() {
        let labels = [
            CableLabel(id: first, curve: cable(through: CGPoint(x: 500, y: 180)), size: CGSize(width: 70, height: 28)),
            CableLabel(id: second, curve: cable(through: CGPoint(x: 500, y: 300)), size: CGSize(width: 70, height: 28)),
        ]
        let positions = CableLabelLayout.place(labels)
        XCTAssertEqual(positions[first]?.center, labels[0].anchor)
        XCTAssertEqual(positions[second]?.center, labels[1].anchor)
        XCTAssertEqual(positions, CableLabelLayout.place(Array(labels.reversed())))
    }

    func testCrossingCablesKeepEachLabelOnItsOwnCable() throws {
        let rising = CableCurve(start: CGPoint(x: 100, y: 300), end: CGPoint(x: 900, y: 100))
        let falling = CableCurve(start: CGPoint(x: 100, y: 100), end: CGPoint(x: 900, y: 300))
        XCTAssertEqual(rising.midpoint, falling.midpoint)
        let size = CGSize(width: 60, height: 28)
        let labels = [
            CableLabel(id: first, curve: rising, size: size),
            CableLabel(id: second, curve: falling, size: size),
        ]
        let positions = CableLabelLayout.place(labels)
        let a = try XCTUnwrap(positions[first])
        let b = try XCTUnwrap(positions[second])
        XCTAssertFalse(a.displaced)
        XCTAssertFalse(b.displaced)
        XCTAssertTrue(rising.contains(a.center))
        XCTAssertTrue(falling.contains(b.center))
        XCTAssertFalse(falling.crosses(a.frame))
        XCTAssertFalse(rising.crosses(b.frame))
        XCTAssertFalse(a.frame.intersects(b.frame))
        XCTAssertEqual(positions, CableLabelLayout.place(Array(labels.reversed())))
    }

    func testLabelStaysAtAFreeMidpointWhenAnotherCableCrossesEveryPosition() throws {
        let curve = CableCurve(start: CGPoint(x: 200, y: 250), end: CGPoint(x: 700, y: 250))
        let crossing = CableCurve(start: CGPoint(x: 150, y: 100), end: CGPoint(x: 750, y: 400))
        let labels = [
            CableLabel(id: first, curve: curve, size: CGSize(width: 400, height: 28)),
            CableLabel(id: second, curve: crossing, size: CGSize(width: 1, height: 1)),
        ]
        let placement = try XCTUnwrap(CableLabelLayout.place(labels)[first])
        XCTAssertEqual(placement.center, curve.midpoint)
        XCTAssertFalse(placement.displaced)
    }

    func testNearParallelCablesKeepBothLabelsOnTheirCables() throws {
        let upper = CableCurve(start: CGPoint(x: 100, y: 200), end: CGPoint(x: 900, y: 210))
        let lower = CableCurve(start: CGPoint(x: 100, y: 210), end: CGPoint(x: 900, y: 200))
        let size = CGSize(width: 60, height: 28)
        let labels = [
            CableLabel(id: first, curve: upper, size: size),
            CableLabel(id: second, curve: lower, size: size),
        ]
        let positions = CableLabelLayout.place(labels)
        let a = try XCTUnwrap(positions[first])
        let b = try XCTUnwrap(positions[second])
        XCTAssertFalse(a.displaced)
        XCTAssertFalse(b.displaced)
        XCTAssertTrue(upper.contains(a.center))
        XCTAssertTrue(lower.contains(b.center))
        XCTAssertFalse(a.frame.intersects(b.frame))
    }

    func testLabelUsesTheOutermostPositionsAlongItsCable() throws {
        let curve = CableCurve(start: CGPoint(x: 200, y: 200), end: CGPoint(x: 800, y: 200))
        let blockedFrom = curve.point(at: 0.18).x
        let obstacle = CGRect(x: blockedFrom, y: 0, width: 1000, height: 400)
        let label = CableLabel(id: first, curve: curve, size: CGSize(width: 10, height: 10))
        let placement = try XCTUnwrap(CableLabelLayout.place([label], obstacles: [obstacle])[first])
        XCTAssertFalse(placement.displaced)
        XCTAssertEqual(placement.center.x, curve.point(at: 0.15).x, accuracy: 0.001)
    }

    func testOverlappingLabelsSlideAlongTheirCable() throws {
        let curve = cable(through: CGPoint(x: 400, y: 160))
        let labels = [first, second].map {
            CableLabel(id: $0, curve: curve, size: CGSize(width: 100, height: 28))
        }
        let positions = CableLabelLayout.place(labels)
        let a = try XCTUnwrap(positions[first])
        let b = try XCTUnwrap(positions[second])
        XCTAssertEqual(a.center, curve.midpoint)
        XCTAssertFalse(b.displaced)
        XCTAssertTrue(curve.contains(b.center))
        XCTAssertFalse(a.frame.intersects(b.frame))
        XCTAssertEqual(positions, CableLabelLayout.place(Array(labels.reversed())))
    }

    func testLabelLeavesAShortCableWithAConnectorToItsMidpoint() throws {
        let curve = CableCurve(start: CGPoint(x: 370, y: 160), end: CGPoint(x: 430, y: 160))
        let labels = [first, second].map {
            CableLabel(id: $0, curve: curve, size: CGSize(width: 100, height: 28))
        }
        let positions = CableLabelLayout.place(labels)
        let a = try XCTUnwrap(positions[first])
        let b = try XCTUnwrap(positions[second])
        XCTAssertEqual(a.center, curve.midpoint)
        XCTAssertTrue(b.displaced)
        XCTAssertEqual(b.anchor, curve.midpoint)
        XCTAssertFalse(a.frame.intersects(b.frame))
        XCTAssertEqual(positions, CableLabelLayout.place(Array(labels.reversed())))
    }

    func testMeasuredLabelSizesAndDeviceBoxesAreRespected() throws {
        let box = CGRect(x: 300, y: 80, width: 200, height: 300)
        let labels = [
            CableLabel(id: first, curve: cable(through: CGPoint(x: 400, y: 180)), size: CGSize(width: 240, height: 64)),
            CableLabel(
                id: second, curve: cable(through: CGPoint(x: 400, y: 180)), size: CGSize(width: 130, height: 40)),
        ]
        let positions = CableLabelLayout.place(labels, obstacles: [box])
        let a = try XCTUnwrap(positions[first])
        let b = try XCTUnwrap(positions[second])
        XCTAssertFalse(a.frame.intersects(box))
        XCTAssertFalse(b.frame.intersects(box))
        XCTAssertFalse(a.frame.intersects(b.frame))
        XCTAssertGreaterThanOrEqual(a.frame.minY, 0)
        XCTAssertGreaterThanOrEqual(b.frame.minY, 0)
    }

    func testCrowdedFallbackRemainsFiniteAndOutsideObstacles() {
        let labels = (1...16).map { index in
            CableLabel(
                id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index))!,
                curve: cable(through: CGPoint(x: 150, y: 80)), size: CGSize(width: 120, height: 28))
        }
        let obstacle = CGRect(x: 0, y: 0, width: 300, height: 10_000)
        let positions = CableLabelLayout.place(labels, obstacles: [obstacle]).values.sorted {
            $0.center.y < $1.center.y
        }
        XCTAssertEqual(positions.count, labels.count)
        for (index, position) in positions.enumerated() {
            XCTAssertTrue(position.center.y.isFinite)
            XCTAssertFalse(position.frame.intersects(obstacle))
            for previous in positions.prefix(index) { XCTAssertFalse(position.frame.intersects(previous.frame)) }
        }
    }
}
