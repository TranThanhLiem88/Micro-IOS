import SwiftUI
import UIKit

enum DXFExporter {
    static func export(project: CADProject) -> URL? {
        var dxf = """
        0
        SECTION
        2
        HEADER
        9
        $ACADVER
        1
        AC1015
        0
        ENDSEC
        0
        SECTION
        2
        ENTITIES
        """
        for entity in project.entities {
            let layerName = project.layers.first(where: { $0.id == entity.layerId })?.name ?? "0"
            switch entity.kind {
            case .point:
                if let p = entity.points.first {
                    dxf += "\n0\nPOINT\n8\n\(layerName)\n10\n\(p.x)\n20\n\(-p.y)\n30\n0.0"
                }
            case .line:
                if entity.points.count >= 2 {
                    let a = entity.points[0], b = entity.points[1]
                    dxf += "\n0\nLINE\n8\n\(layerName)\n10\n\(a.x)\n20\n\(-a.y)\n11\n\(b.x)\n21\n\(-b.y)"
                }
            case .circle:
                if entity.points.count >= 2 {
                    let c = entity.points[0], r = c.distance(to: entity.points[1])
                    dxf += "\n0\nCIRCLE\n8\n\(layerName)\n10\n\(c.x)\n20\n\(-c.y)\n40\n\(r)"
                }
            case .polyline, .polygon, .rectangle:
                let pts: [CADPoint]
                if entity.kind == .rectangle && entity.points.count >= 2 {
                    let a = entity.points[0], b = entity.points[1]
                    pts = [a, CADPoint(x: b.x, y: a.y), b, CADPoint(x: a.x, y: b.y)]
                } else {
                    pts = entity.points
                }
                let flag = (entity.kind == .polygon || entity.kind == .rectangle) ? 1 : 0
                dxf += "\n0\nLWPOLYLINE\n8\n\(layerName)\n90\n\(pts.count)\n70\n\(flag)"
                for p in pts { dxf += "\n10\n\(p.x)\n20\n\(-p.y)" }
            case .text:
                if let p = entity.points.first {
                    dxf += "\n0\nTEXT\n8\n\(layerName)\n10\n\(p.x)\n20\n\(-p.y)\n40\n12.0\n1\n\(entity.label)"
                }
            }
        }
        dxf += "\n0\nENDSEC\n0\nEOF\n"
        let safe = project.name.replacingOccurrences(of: " ", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).dxf")
        try? dxf.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

enum PNGExporter {
    static func export(project: CADProject, size: CGSize = CGSize(width: 2048, height: 2048)) -> URL? {
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            cg.setFillColor(UIColor(red: 0.08, green: 0.10, blue: 0.13, alpha: 1).cgColor)
            cg.fill(CGRect(origin: .zero, size: size))

            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.08).cgColor)
            cg.setLineWidth(1)
            let step: CGFloat = 64
            for x in stride(from: CGFloat(0), through: size.width, by: step) {
                cg.move(to: CGPoint(x: x, y: 0))
                cg.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: CGFloat(0), through: size.height, by: step) {
                cg.move(to: CGPoint(x: 0, y: y))
                cg.addLine(to: CGPoint(x: size.width, y: y))
            }
            cg.strokePath()

            let layerMap = Dictionary(uniqueKeysWithValues: project.layers.map { ($0.id, $0) })
            let visibleEntities = project.entities.filter { layerMap[$0.layerId]?.isVisible == true }
            let allPts = visibleEntities.flatMap { $0.points }

            var minX = allPts.map(\.x).min() ?? 0
            var maxX = allPts.map(\.x).max() ?? 100
            var minY = allPts.map(\.y).min() ?? 0
            var maxY = allPts.map(\.y).max() ?? 100
            if maxX - minX < 1 { minX -= 50; maxX += 50 }
            if maxY - minY < 1 { minY -= 50; maxY += 50 }

            let pad: CGFloat = 140
            let scaleX = (size.width - pad * 2) / CGFloat(maxX - minX)
            let scaleY = (size.height - pad * 2) / CGFloat(maxY - minY)
            let scale = min(scaleX, scaleY)
            let offsetX = (size.width - CGFloat(maxX - minX) * scale) / 2.0
            let offsetY = (size.height - CGFloat(maxY - minY) * scale) / 2.0

            let mapPt: (CADPoint) -> CGPoint = { p in
                CGPoint(x: CGFloat(p.x - minX) * scale + offsetX,
                        y: CGFloat(p.y - minY) * scale + offsetY)
            }

            for entity in visibleEntities {
                guard let layer = layerMap[entity.layerId] else { continue }
                let uiColor = Color(hex: layer.colorHex).uiColor
                cg.setStrokeColor(uiColor.cgColor)
                cg.setFillColor(uiColor.cgColor)
                cg.setLineWidth(max(3.0, CGFloat(layer.lineWidth) * 1.6))

                let pts = entity.points.map(mapPt)
                switch entity.kind {
                case .point:
                    if let p = pts.first {
                        cg.fillEllipse(in: CGRect(x: p.x - 8, y: p.y - 8, width: 16, height: 16))
                        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 28), .foregroundColor: uiColor]
                        (entity.label as NSString).draw(at: CGPoint(x: p.x + 12, y: p.y - 16), withAttributes: attrs)
                    }
                case .line:
                    if pts.count >= 2 {
                        cg.move(to: pts[0]); cg.addLine(to: pts[1]); cg.strokePath()
                    }
                case .polyline, .polygon:
                    if pts.count >= 2 {
                        cg.move(to: pts[0])
                        for p in pts.dropFirst() { cg.addLine(to: p) }
                        if entity.kind == .polygon {
                            cg.closePath()
                            cg.setFillColor(uiColor.withAlphaComponent(0.2).cgColor)
                            cg.drawPath(using: .fillStroke)
                        } else {
                            cg.strokePath()
                        }
                    }
                case .rectangle:
                    if pts.count >= 2 {
                        let rect = CGRect(x: min(pts[0].x, pts[1].x), y: min(pts[0].y, pts[1].y),
                                          width: abs(pts[1].x - pts[0].x), height: abs(pts[1].y - pts[0].y))
                        cg.stroke(rect)
                    }
                case .circle:
                    if pts.count >= 2 {
                        let r = hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y)
                        cg.strokeEllipse(in: CGRect(x: pts[0].x - r, y: pts[0].y - r, width: r * 2, height: r * 2))
                    }
                case .text:
                    if let p = pts.first {
                        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 34), .foregroundColor: uiColor]
                        (entity.label as NSString).draw(at: p, withAttributes: attrs)
                    }
                }
            }

            let title = "\(project.name) — MicroCAD Free (iOS)"
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 30), .foregroundColor: UIColor.white.withAlphaComponent(0.75)]
            (title as NSString).draw(at: CGPoint(x: 40, y: size.height - 70), withAttributes: titleAttrs)
        }

        let safe = project.name.replacingOccurrences(of: " ", with: "_")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(safe).png")
        guard let data = img.pngData() else { return nil }
        try? data.write(to: url)
        return url
    }
}
