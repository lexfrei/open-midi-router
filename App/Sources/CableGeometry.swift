import SwiftUI

struct CableCurve: Equatable {
    let start: CGPoint
    let end: CGPoint
    private var bend: Double { max(60, abs(end.x - start.x) * 0.45) }
    var midpoint: CGPoint { point(at: 0.5) }
    var path: Path {
        Path { path in
            path.move(to: start)
            path.addCurve(
                to: end, control1: CGPoint(x: start.x + bend, y: start.y),
                control2: CGPoint(x: end.x - bend, y: end.y))
        }
    }
    func contains(_ point: CGPoint) -> Bool {
        path.cgPath.copy(strokingWithWidth: 20, lineCap: .round, lineJoin: .round, miterLimit: 1).contains(point)
    }
    func crosses(_ rect: CGRect) -> Bool { CablePolyline(self).crosses(rect) }
    func point(at t: Double) -> CGPoint {
        let u = 1 - t
        return CGPoint(
            x: u * u * u * start.x + 3 * u * u * t * (start.x + bend)
                + 3 * u * t * t * (end.x - bend) + t * t * t * end.x,
            y: u * u * u * start.y + 3 * u * u * t * start.y
                + 3 * u * t * t * end.y + t * t * t * end.y)
    }
}

// Label layout runs on every patchbay redraw; stroking the Bézier path per check is too slow there.
struct CablePolyline {
    private let points: [CGPoint]
    private let bounds: CGRect

    init(_ curve: CableCurve, segments: Int = 48) {
        points = (0...segments).map { curve.point(at: Double($0) / Double(segments)) }
        let xs = points.map(\.x)
        let ys = points.map(\.y)
        bounds = CGRect(
            x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }

    func crosses(_ rect: CGRect) -> Bool {
        guard bounds.insetBy(dx: -2, dy: -2).intersects(rect) else { return false }
        return zip(points, points.dropFirst()).contains {
            Self.segment($0, $1, intersects: rect.insetBy(dx: -1, dy: -1))
        }
    }

    // Liang–Barsky clipping: the segment intersects the rectangle when the clipped interval is non-empty.
    private static func segment(_ a: CGPoint, _ b: CGPoint, intersects rect: CGRect) -> Bool {
        let dx = b.x - a.x
        let dy = b.y - a.y
        var lower = 0.0
        var upper = 1.0
        for (p, q) in [(-dx, a.x - rect.minX), (dx, rect.maxX - a.x), (-dy, a.y - rect.minY), (dy, rect.maxY - a.y)] {
            if p == 0 {
                if q < 0 { return false }
                continue
            }
            let t = q / p
            if p < 0 { lower = max(lower, t) } else { upper = min(upper, t) }
            if lower > upper { return false }
        }
        return true
    }
}

struct CableLabel {
    let id: UUID
    let curve: CableCurve
    let size: CGSize
    var anchor: CGPoint { curve.midpoint }
}

struct CableLabelPlacement: Equatable {
    let anchor: CGPoint
    let center: CGPoint
    let size: CGSize
    var displaced: Bool { center != anchor }
    var frame: CGRect {
        CGRect(
            x: center.x - size.width / 2, y: center.y - size.height / 2,
            width: size.width, height: size.height)
    }
}

enum CableLabelLayout {
    private static let positionsAlongCable: [Double] =
        [0.5]
        + (1...7).flatMap { (step: Int) -> [Double] in
            let offset = Double(step) * 0.05
            return [0.5 - offset, 0.5 + offset]
        }

    static func place(_ labels: [CableLabel], obstacles: [CGRect] = []) -> [UUID: CableLabelPlacement] {
        var occupied = obstacles
        var placements: [UUID: CableLabelPlacement] = [:]
        let cables = labels.map { (curve: $0.curve, polyline: CablePolyline($0.curve)) }
        for label in labels.sorted(by: { $0.id.uuidString < $1.id.uuidString }) {
            let size = CGSize(width: max(1, label.size.width), height: max(1, label.size.height))
            func available(_ center: CGPoint) -> Bool {
                let frame = CableLabelPlacement(anchor: label.anchor, center: center, size: size).frame
                return frame.minY >= 0 && !occupied.contains { $0.intersects(frame.insetBy(dx: -4, dy: -4)) }
            }
            // A label that another cable passes through cannot be attributed to its own cable.
            let otherCables = cables.filter { $0.curve != label.curve }.map(\.polyline)
            let onCable =
                positionsAlongCable.lazy.map { label.curve.point(at: $0) }.first { center in
                    let frame = CableLabelPlacement(anchor: center, center: center, size: size).frame
                    return available(center) && !otherCables.contains { $0.crosses(frame) }
                }
                ?? positionsAlongCable.lazy.map { label.curve.point(at: $0) }.first(where: available)
            if let onCable {
                let placement = CableLabelPlacement(anchor: onCable, center: onCable, size: size)
                placements[label.id] = placement
                occupied.append(placement.frame)
                continue
            }
            var alternative: CGPoint?
            for row in 1...(labels.count + obstacles.count + 1) {
                for direction in [1.0, -1.0] {
                    let candidate = CGPoint(
                        x: label.anchor.x,
                        y: label.anchor.y + direction * Double(row) * (size.height + 8))
                    if available(candidate) {
                        alternative = candidate
                        break
                    }
                }
                if alternative != nil { break }
            }
            let bottom = max(0, label.anchor.y, occupied.map(\.maxY).max() ?? 0)
            let center = alternative ?? CGPoint(x: label.anchor.x, y: bottom + size.height / 2 + 8)
            let placement = CableLabelPlacement(anchor: label.anchor, center: center, size: size)
            placements[label.id] = placement
            occupied.append(placement.frame)
        }
        return placements
    }
}

struct RouteLabelSizes: PreferenceKey {
    static var defaultValue: [UUID: CGSize] { [:] }
    static func reduce(value: inout [UUID: CGSize], nextValue: () -> [UUID: CGSize]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}
