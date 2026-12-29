import SwiftUI

@MainActor
final class CADViewModel: ObservableObject {
    @Published var projects: [CADProject] = []
    @Published var currentProjectIndex: Int = 0
    @Published var activeTool: CADTool = .line
    @Published var basemap: BasemapOption = .none
    @Published var snapEnabled: Bool = true
    @Published var activeLayerId: UUID
    @Published var draftPoints: [CADPoint] = []
    @Published var lastSnapPoint: CADPoint? = nil
    @Published var statusMessage: String = "Sẵn sàng vẽ — Chế độ ngoại tuyến không cần kích hoạt"
    @Published var pendingText: String = "Mốc A1"

    @Published var canvasOffset: CGSize = .zero
    @Published var canvasScale: CGFloat = 1.0

    private var undoStack: [[CADEntity]] = []
    private var redoStack: [[CADEntity]] = []
    private let storageKey = "MicroCAD_Free_iOS_Projects_v2"

    var currentProject: CADProject {
        get { projects[currentProjectIndex] }
        set {
            projects[currentProjectIndex] = newValue
            projects[currentProjectIndex].updatedAt = Date()
            saveToDisk()
        }
    }

    init() {
        let defaultLayer = CADLayer(name: "0 - Mặc định", colorHex: "#00E5FF")
        let surveyLayer = CADLayer(name: "Đo đạc VN-2000", colorHex: "#FFD600")
        self.activeLayerId = defaultLayer.id

        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([CADProject].self, from: data),
           !decoded.isEmpty {
            self.projects = decoded
            self.activeLayerId = decoded[0].layers.first?.id ?? defaultLayer.id
        } else {
            let sample = CADProject(
                name: "Bản vẽ thực địa 01",
                layers: [defaultLayer, surveyLayer],
                entities: []
            )
            self.projects = [sample]
            self.activeLayerId = defaultLayer.id
        }
    }

    func screenToWorld(_ screenPt: CGPoint) -> CADPoint {
        CADPoint(
            x: (screenPt.x - canvasOffset.width) / canvasScale,
            y: (screenPt.y - canvasOffset.height) / canvasScale
        )
    }

    func worldToScreen(_ pt: CADPoint) -> CGPoint {
        CGPoint(
            x: pt.x * canvasScale + canvasOffset.width,
            y: pt.y * canvasScale + canvasOffset.height
        )
    }

    func snapPoint(_ raw: CADPoint) -> CADPoint {
        guard snapEnabled else { lastSnapPoint = nil; return raw }
        let threshold = 20.0 / Double(canvasScale)
        var best: CADPoint? = nil
        var minDist = threshold

        let visibleLayerIds = Set(currentProject.layers.filter(\.isVisible).map(\.id))
        let visibleEntities = currentProject.entities.filter { visibleLayerIds.contains($0.layerId) }
        var allSegments: [Segment] = []

        for entity in visibleEntities {
            for p in entity.points {
                let d = raw.distance(to: p)
                if d < minDist { minDist = d; best = p }
            }
            let segs = GeometryEngine.segments(of: entity)
            allSegments.append(contentsOf: segs)
            for s in segs {
                let mid = CADPoint(x: (s.a.x + s.b.x) / 2, y: (s.a.y + s.b.y) / 2)
                let d = raw.distance(to: mid)
                if d < minDist { minDist = d; best = mid }
            }
        }
        if allSegments.count <= 150 {
            for i in 0..<allSegments.count {
                for j in (i + 1)..<allSegments.count {
                    if let hit = GeometryEngine.segmentIntersection(allSegments[i], allSegments[j]) {
                        let d = raw.distance(to: hit.pt)
                        if d < minDist { minDist = d; best = hit.pt }
                    }
                }
            }
        }
        lastSnapPoint = best
        return best ?? raw
    }

    func handleTap(at screenPoint: CGPoint) {
        guard activeTool != .pan else { return }
        let rawWorld = screenToWorld(screenPoint)

        if activeTool == .delete { deleteNearest(at: rawWorld); return }
        if activeTool == .trim { performTrim(at: rawWorld); return }
        if activeTool == .extend { performExtend(at: rawWorld); return }

        if let layer = currentProject.layers.first(where: { $0.id == activeLayerId }), layer.isLocked {
            statusMessage = "Lớp hiện tại đang bị khóa!"
            return
        }

        let pt = snapPoint(rawWorld)

        switch activeTool {
        case .point:
            commitEntity(CADEntity(kind: .point, points: [pt], label: "P\(currentProject.entities.count + 1)", layerId: activeLayerId))
            statusMessage = String(format: "Đã cắm điểm (X: %.2f, Y: %.2f)", pt.x, pt.y)

        case .text:
            commitEntity(CADEntity(kind: .text, points: [pt], label: pendingText, layerId: activeLayerId))
            statusMessage = "Đã chèn chữ: \(pendingText)"

        case .line, .rectangle, .circle:
            draftPoints.append(pt)
            if draftPoints.count == 2 {
                let kind: CADEntityKind = activeTool == .line ? .line : (activeTool == .rectangle ? .rectangle : .circle)
                commitEntity(CADEntity(kind: kind, points: draftPoints, layerId: activeLayerId))
                let dist = draftPoints[0].distance(to: draftPoints[1])
                statusMessage = String(format: "Chiều dài / Bán kính: %.2f m", dist)
                draftPoints.removeAll()
            } else {
                statusMessage = "Chạm điểm thứ 2..."
            }

        case .polyline, .polygon:
            draftPoints.append(pt)
            updateLiveMeasurement(closed: activeTool == .polygon)

        case .measureDistance:
            draftPoints.append(pt)
            updateLiveMeasurement(closed: false)

        case .measureArea:
            draftPoints.append(pt)
            updateLiveMeasurement(closed: true)

        default:
            break
        }
    }

    private func findNearestEntity(at worldPt: CADPoint) -> CADEntity? {
        let hitRadius = 22.0 / Double(canvasScale)
        let visibleIds = Set(currentProject.layers.filter { $0.isVisible && !$0.isLocked }.map(\.id))
        var best: CADEntity? = nil
        var bestDist = hitRadius
        for e in currentProject.entities where visibleIds.contains(e.layerId) {
            let d = GeometryEngine.distanceToEntity(worldPt, e)
            if d < bestDist { bestDist = d; best = e }
        }
        return best
    }

    private func deleteNearest(at worldPt: CADPoint) {
        guard let target = findNearestEntity(at: worldPt) else {
            statusMessage = "Không tìm thấy đối tượng gần điểm chạm."
            return
        }
        pushUndo()
        var proj = currentProject
        proj.entities.removeAll { $0.id == target.id }
        currentProject = proj
        statusMessage = "Đã xóa đối tượng."
    }

    private func performTrim(at worldPt: CADPoint) {
        guard let target = findNearestEntity(at: worldPt) else {
            statusMessage = "Trim: Chạm trực tiếp vào phần đoạn thẳng cần cắt."
            return
        }
        guard let replacements = GeometryEngine.trimLine(target: target, tapPoint: worldPt, allEntities: currentProject.entities) else {
            statusMessage = "Trim: Đoạn thẳng chưa giao cắt với đối tượng nào."
            return
        }
        pushUndo()
        var proj = currentProject
        proj.entities.removeAll { $0.id == target.id }
        proj.entities.append(contentsOf: replacements)
        currentProject = proj
        statusMessage = "Đã cắt (Trim) thành công."
    }

    private func performExtend(at worldPt: CADPoint) {
        guard let target = findNearestEntity(at: worldPt) else {
            statusMessage = "Extend: Chạm gần đầu mút đoạn thẳng cần kéo dài."
            return
        }
        guard let extended = GeometryEngine.extendLine(target: target, tapPoint: worldPt, allEntities: currentProject.entities) else {
            statusMessage = "Extend: Không tìm thấy biên giao cắt phía trước đầu mút."
            return
        }
        pushUndo()
        var proj = currentProject
        if let idx = proj.entities.firstIndex(where: { $0.id == target.id }) {
            proj.entities[idx] = extended
            currentProject = proj
            statusMessage = "Đã nối dài (Extend) tới biên giao cắt."
        }
    }

    func finishDraft() {
        guard !draftPoints.isEmpty else { return }
        if activeTool == .polyline && draftPoints.count >= 2 {
            commitEntity(CADEntity(kind: .polyline, points: draftPoints, layerId: activeLayerId))
        } else if activeTool == .polygon && draftPoints.count >= 3 {
            commitEntity(CADEntity(kind: .polygon, points: draftPoints, layerId: activeLayerId))
        }
        draftPoints.removeAll()
    }

    func addPointByCoordinates(x: Double, y: Double, label: String) {
        let pt = CADPoint(x: x, y: y)
        commitEntity(CADEntity(kind: .point, points: [pt], label: label, layerId: activeLayerId))
        statusMessage = String(format: "Đã cắm mốc %@ (%.2f, %.2f)", label, x, y)
    }

    private func updateLiveMeasurement(closed: Bool) {
        guard draftPoints.count >= 2 else {
            statusMessage = "Chạm điểm tiếp theo..."
            return
        }
        var perimeter = 0.0
        for i in 0..<(draftPoints.count - 1) {
            perimeter += draftPoints[i].distance(to: draftPoints[i + 1])
        }
        if closed && draftPoints.count >= 3 {
            perimeter += draftPoints.last!.distance(to: draftPoints.first!)
            let area = GeometryEngine.polygonArea(draftPoints)
            statusMessage = String(format: "Diện tích: %.2f m² | Chu vi: %.2f m", area, perimeter)
        } else {
            statusMessage = String(format: "Tổng khoảng cách: %.2f m", perimeter)
        }
    }

    private func pushUndo() {
        undoStack.append(currentProject.entities)
        redoStack.removeAll()
    }

    private func commitEntity(_ entity: CADEntity) {
        pushUndo()
        var proj = currentProject
        proj.entities.append(entity)
        currentProject = proj
    }

    func undo() {
        guard let prev = undoStack.popLast() else { return }
        redoStack.append(currentProject.entities)
        var proj = currentProject
        proj.entities = prev
        currentProject = proj
        statusMessage = "Hoàn tác (Undo)"
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(currentProject.entities)
        var proj = currentProject
        proj.entities = next
        currentProject = proj
        statusMessage = "Làm lại (Redo)"
    }

    func addLayer(name: String, colorHex: String) {
        var proj = currentProject
        let newLayer = CADLayer(name: name, colorHex: colorHex)
        proj.layers.append(newLayer)
        currentProject = proj
        activeLayerId = newLayer.id
    }

    func toggleLayerVisibility(_ layerId: UUID) {
        var proj = currentProject
        if let idx = proj.layers.firstIndex(where: { $0.id == layerId }) {
            proj.layers[idx].isVisible.toggle()
            currentProject = proj
        }
    }

    func toggleLayerLock(_ layerId: UUID) {
        var proj = currentProject
        if let idx = proj.layers.firstIndex(where: { $0.id == layerId }) {
            proj.layers[idx].isLocked.toggle()
            currentProject = proj
        }
    }

    func createProject(name: String) {
        let defaultLayer = CADLayer(name: "0 - Mặc định", colorHex: "#00E5FF")
        let proj = CADProject(name: name, layers: [defaultLayer], entities: [])
        projects.append(proj)
        currentProjectIndex = projects.count - 1
        activeLayerId = defaultLayer.id
        draftPoints.removeAll()
        saveToDisk()
    }

    func resetView() {
        canvasOffset = .zero
        canvasScale = 1.0
    }

    private func saveToDisk() {
        if let data = try? JSONEncoder().encode(projects) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
