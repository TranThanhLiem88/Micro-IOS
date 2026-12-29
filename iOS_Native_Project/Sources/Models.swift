import SwiftUI

enum CADTool: String, CaseIterable, Identifiable {
    case pan = "Di chuyển"
    case point = "Điểm"
    case line = "Đoạn thẳng"
    case polyline = "Đa tuyến"
    case polygon = "Vùng"
    case rectangle = "Chữ nhật"
    case circle = "Tròn"
    case text = "Chữ"
    case trim = "Cắt (Trim)"
    case extend = "Nối (Extend)"
    case delete = "Xóa"
    case measureDistance = "Đo dài"
    case measureArea = "Đo diện tích"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .pan: return "hand.draw"
        case .point: return "mappin.and.ellipse"
        case .line: return "line.diagonal"
        case .polyline: return "point.topleft.down.curvedto.point.bottomright.up"
        case .polygon: return "pentagon"
        case .rectangle: return "rectangle"
        case .circle: return "circle"
        case .text: return "textformat"
        case .trim: return "scissors"
        case .extend: return "arrow.up.right.and.arrow.down.left.rectangle"
        case .delete: return "trash"
        case .measureDistance: return "ruler"
        case .measureArea: return "square.dashed"
        }
    }
}

enum BasemapOption: String, CaseIterable, Identifiable {
    case none = "Nền CAD tối"
    case road = "Đường phố"
    case satellite = "Vệ tinh"
    case hybrid = "Hỗn hợp"

    var id: String { rawValue }
}

struct CADPoint: Codable, Equatable, Hashable {
    var x: Double
    var y: Double

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }

    func distance(to other: CADPoint) -> Double {
        hypot(other.x - x, other.y - y)
    }
}

struct CADLayer: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var isVisible: Bool = true
    var isLocked: Bool = false
    var colorHex: String = "#00E5FF"
    var lineWidth: Double = 2.0
}

enum CADEntityKind: String, Codable {
    case point, line, polyline, polygon, rectangle, circle, text
}

struct CADEntity: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var kind: CADEntityKind
    var points: [CADPoint]
    var label: String = ""
    var layerId: UUID
}

struct CADProject: Identifiable, Codable {
    var id: UUID = UUID()
    var name: String
    var updatedAt: Date = Date()
    var layers: [CADLayer]
    var entities: [CADEntity]
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    var uiColor: UIColor {
        UIColor(self)
    }
}
