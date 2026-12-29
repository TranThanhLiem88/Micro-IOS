import Foundation

struct Segment {
    let a: CADPoint
    let b: CADPoint
}

/// Bộ xử lý hình học CAD 2D: Giao điểm, Cắt (Trim), Nối (Extend), Bắt điểm (OSNAP), Đo đạc
enum GeometryEngine {

    static func segments(of entity: CADEntity) -> [Segment] {
        switch entity.kind {
        case .line:
            guard entity.points.count >= 2 else { return [] }
            return [Segment(a: entity.points[0], b: entity.points[1])]
        case .polyline:
            guard entity.points.count >= 2 else { return [] }
            return (0..<(entity.points.count - 1)).map { Segment(a: entity.points[$0], b: entity.points[$0 + 1]) }
        case .polygon:
            guard entity.points.count >= 3 else { return [] }
            var segs = (0..<(entity.points.count - 1)).map { Segment(a: entity.points[$0], b: entity.points[$0 + 1]) }
            segs.append(Segment(a: entity.points.last!, b: entity.points.first!))
            return segs
        case .rectangle:
            guard entity.points.count >= 2 else { return [] }
            let p1 = entity.points[0], p2 = entity.points[1]
            let c1 = p1
            let c2 = CADPoint(x: p2.x, y: p1.y)
            let c3 = p2
            let c4 = CADPoint(x: p1.x, y: p2.y)
            return [Segment(a: c1, b: c2), Segment(a: c2, b: c3), Segment(a: c3, b: c4), Segment(a: c4, b: c1)]
        default:
            return []
        }
    }

    static func distancePointToSegment(_ p: CADPoint, _ s: Segment) -> (dist: Double, t: Double, closest: CADPoint) {
        let dx = s.b.x - s.a.x
        let dy = s.b.y - s.a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 1e-12 else { return (p.distance(to: s.a), 0, s.a) }
        let t = max(0.0, min(1.0, ((p.x - s.a.x) * dx + (p.y - s.a.y) * dy) / len2))
        let proj = CADPoint(x: s.a.x + t * dx, y: s.a.y + t * dy)
        return (p.distance(to: proj), t, proj)
    }

    static func distanceToEntity(_ p: CADPoint, _ entity: CADEntity) -> Double {
        switch entity.kind {
        case .point, .text:
            guard let pt = entity.points.first else { return .infinity }
            return p.distance(to: pt)
        case .circle:
            guard entity.points.count >= 2 else { return .infinity }
            let r = entity.points[0].distance(to: entity.points[1])
            return abs(p.distance(to: entity.points[0]) - r)
        default:
            return segments(of: entity).map { distancePointToSegment(p, $0).dist }.min() ?? .infinity
        }
    }

    static func segmentIntersection(_ s1: Segment, _ s2: Segment) -> (pt: CADPoint, t1: Double, t2: Double)? {
        let x1 = s1.a.x, y1 = s1.a.y, x2 = s1.b.x, y2 = s1.b.y
        let x3 = s2.a.x, y3 = s2.a.y, x4 = s2.b.x, y4 = s2.b.y
        let denom = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        guard abs(denom) > 1e-9 else { return nil }
        let t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / denom
        let u = -((x1 - x2) * (y1 - y3) - (y1 - y2) * (x1 - x3)) / denom
        guard t >= -1e-6 && t <= 1.0 + 1e-6 && u >= -1e-6 && u <= 1.0 + 1e-6 else { return nil }
        let pt = CADPoint(x: x1 + t * (x2 - x1), y: y1 + t * (y2 - y1))
        return (pt, max(0, min(1, t)), max(0, min(1, u)))
    }

    static func raySegmentIntersection(origin: CADPoint, dir: CADPoint, seg: Segment) -> (pt: CADPoint, tRay: Double)? {
        let x1 = origin.x, y1 = origin.y
        let x2 = origin.x + dir.x, y2 = origin.y + dir.y
        let x3 = seg.a.x, y3 = seg.a.y, x4 = seg.b.x, y4 = seg.b.y
        let denom = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
        guard abs(denom) > 1e-9 else { return nil }
        let tRay = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / denom
        let u = -((x1 - x2) * (y1 - y3) - (y1 - y2) * (x1 - x3)) / denom
        guard tRay > 1e-4 && u >= -1e-6 && u <= 1.0 + 1e-6 else { return nil }
        let pt = CADPoint(x: origin.x + tRay * dir.x, y: origin.y + tRay * dir.y)
        return (pt, tRay)
    }

    static func lineCircleIntersections(a: CADPoint, b: CADPoint, center: CADPoint, radius: Double, segmentOnly: Bool) -> [(pt: CADPoint, t: Double)] {
        let dx = b.x - a.x, dy = b.y - a.y
        let fx = a.x - center.x, fy = a.y - center.y
        let A = dx * dx + dy * dy
        guard A > 1e-12 else { return [] }
        let B = 2.0 * (fx * dx + fy * dy)
        let C = fx * fx + fy * fy - radius * radius
        let disc = B * B - 4.0 * A * C
        guard disc >= 0 else { return [] }
        let sqrtD = sqrt(disc)
        var results: [(CADPoint, Double)] = []
        for t in [(-B - sqrtD) / (2 * A), (-B + sqrtD) / (2 * A)] {
            if !segmentOnly || (t >= 0 && t <= 1) {
                results.append((CADPoint(x: a.x + t * dx, y: a.y + t * dy), t))
            }
        }
        return results
    }

    static func trimLine(target: CADEntity, tapPoint: CADPoint, allEntities: [CADEntity]) -> [CADEntity]? {
        guard target.kind == .line, target.points.count >= 2 else { return nil }
        let seg = Segment(a: target.points[0], b: target.points[1])
        let clickT = distancePointToSegment(tapPoint, seg).t

        var cutTs: [Double] = [0.0, 1.0]
        for other in allEntities where other.id != target.id {
            if other.kind == .circle, other.points.count >= 2 {
                let r = other.points[0].distance(to: other.points[1])
                for hit in lineCircleIntersections(a: seg.a, b: seg.b, center: other.points[0], radius: r, segmentOnly: true) {
                    if hit.t > 1e-4 && hit.t < 1.0 - 1e-4 { cutTs.append(hit.t) }
                }
            } else {
                for oseg in segments(of: other) {
                    if let hit = segmentIntersection(seg, oseg), hit.t1 > 1e-4 && hit.t1 < 1.0 - 1e-4 {
                        cutTs.append(hit.t1)
                    }
                }
            }
        }
        cutTs.sort()
        var uniqueTs: [Double] = []
        for t in cutTs {
            if uniqueTs.last == nil || abs(t - uniqueTs.last!) > 1e-4 { uniqueTs.append(t) }
        }
        guard uniqueTs.count > 2 else { return nil }

        var result: [CADEntity] = []
        let pointAt: (Double) -> CADPoint = { t in
            CADPoint(x: seg.a.x + t * (seg.b.x - seg.a.x), y: seg.a.y + t * (seg.b.y - seg.a.y))
        }
        var lower: Double = 0.0
        var upper: Double = 1.0
        for i in 0..<(uniqueTs.count - 1) {
            if clickT >= uniqueTs[i] && clickT <= uniqueTs[i + 1] {
                lower = uniqueTs[i]
                upper = uniqueTs[i + 1]
                break
            }
        }
        if lower > 1e-4 {
            result.append(CADEntity(kind: .line, points: [seg.a, pointAt(lower)], layerId: target.layerId))
        }
        if upper < 1.0 - 1e-4 {
            result.append(CADEntity(kind: .line, points: [pointAt(upper), seg.b], layerId: target.layerId))
        }
        return result
    }

    static func extendLine(target: CADEntity, tapPoint: CADPoint, allEntities: [CADEntity]) -> CADEntity? {
        guard target.kind == .line, target.points.count >= 2 else { return nil }
        let p0 = target.points[0], p1 = target.points[1]
        let extendEnd = tapPoint.distance(to: p1) < tapPoint.distance(to: p0)
        let origin = extendEnd ? p1 : p0
        let base = extendEnd ? p0 : p1
        let len = base.distance(to: origin)
        guard len > 1e-9 else { return nil }
        let dir = CADPoint(x: (origin.x - base.x) / len, y: (origin.y - base.y) / len)

        var bestHit: (pt: CADPoint, dist: Double)? = nil
        for other in allEntities where other.id != target.id {
            if other.kind == .circle, other.points.count >= 2 {
                let r = other.points[0].distance(to: other.points[1])
                let far = CADPoint(x: origin.x + dir.x, y: origin.y + dir.y)
                for hit in lineCircleIntersections(a: origin, b: far, center: other.points[0], radius: r, segmentOnly: false) {
                    if hit.t > 1e-4 {
                        if bestHit == nil || hit.t < bestHit!.dist {
                            bestHit = (hit.pt, hit.t)
                        }
                    }
                }
            } else {
                for oseg in segments(of: other) {
                    if let hit = raySegmentIntersection(origin: origin, dir: dir, seg: oseg) {
                        if bestHit == nil || hit.tRay < bestHit!.dist {
                            bestHit = (hit.pt, hit.tRay)
                        }
                    }
                }
            }
        }
        guard let hit = bestHit else { return nil }
        var updated = target
        updated.points = extendEnd ? [p0, hit.pt] : [hit.pt, p1]
        return updated
    }

    static func polygonArea(_ pts: [CADPoint]) -> Double {
        guard pts.count >= 3 else { return 0 }
        var sum = 0.0
        for i in 0..<pts.count {
            let j = (i + 1) % pts.count
            sum += pts[i].x * pts[j].y - pts[j].x * pts[i].y
        }
        return abs(sum) / 2.0
    }
}
