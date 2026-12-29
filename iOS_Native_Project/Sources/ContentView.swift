import SwiftUI
import MapKit

struct ContentView: View {
    @StateObject private var vm = CADViewModel()
    @State private var showLayers = false
    @State private var showVN2000 = false
    @State private var showProjects = false
    @State private var showExport = false
    @State private var dragStartOffset: CGSize? = nil
    @State private var pinchStartScale: CGFloat? = nil

    @State private var cameraPosition: MapCameraPosition = .region(
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 21.3256, longitude: 103.9188),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        )
    )

    var body: some View {
        NavigationStack {
            ZStack {
                if vm.basemap == .none {
                    Color(red: 0.08, green: 0.10, blue: 0.13).ignoresSafeArea()
                } else {
                    Map(position: $cameraPosition)
                        .mapStyle(currentMapStyle)
                        .ignoresSafeArea()
                }

                Canvas { context, size in
                    drawGrid(in: context, size: size)
                    drawEntities(in: context)
                    drawDraft(in: context)
                    if let snap = vm.lastSnapPoint {
                        let sp = vm.worldToScreen(snap)
                        let rect = CGRect(x: sp.x - 7, y: sp.y - 7, width: 14, height: 14)
                        context.stroke(Path(rect), with: .color(.green), lineWidth: 2)
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture().onEnded { value in
                        vm.handleTap(at: value.location)
                    }
                )
                .simultaneousGesture(
                    DragGesture()
                        .onChanged { value in
                            guard vm.activeTool == .pan else { return }
                            if dragStartOffset == nil { dragStartOffset = vm.canvasOffset }
                            if let start = dragStartOffset {
                                vm.canvasOffset = CGSize(
                                    width: start.width + value.translation.width,
                                    height: start.height + value.translation.height
                                )
                            }
                        }
                        .onEnded { _ in dragStartOffset = nil }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { value in
                            if pinchStartScale == nil { pinchStartScale = vm.canvasScale }
                            if let start = pinchStartScale {
                                vm.canvasScale = max(0.2, min(12.0, start * value))
                            }
                        }
                        .onEnded { _ in pinchStartScale = nil }
                )

                VStack {
                    HStack {
                        Text(vm.statusMessage)
                            .font(.caption.bold())
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Spacer()
                        if !vm.draftPoints.isEmpty {
                            Button("Xong") { vm.finishDraft() }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.mini)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                    .padding(.horizontal)

                    Spacer()

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(CADTool.allCases) { tool in
                                Button {
                                    vm.draftPoints.removeAll()
                                    vm.activeTool = tool
                                } label: {
                                    VStack(spacing: 4) {
                                        Image(systemName: tool.icon)
                                            .font(.system(size: 17))
                                        Text(tool.rawValue)
                                            .font(.caption2)
                                            .lineLimit(1)
                                    }
                                    .frame(width: 72, height: 54)
                                    .background(vm.activeTool == tool ? Color.blue : Color.black.opacity(0.72))
                                    .foregroundColor(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        }
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    }
                }
            }
            .navigationTitle(vm.currentProject.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { showProjects = true } label: { Image(systemName: "folder") }
                    Button { vm.undo() } label: { Image(systemName: "arrow.uturn.backward") }
                    Button { vm.redo() } label: { Image(systemName: "arrow.uturn.forward") }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        vm.snapEnabled.toggle()
                        vm.statusMessage = vm.snapEnabled ? "Bắt điểm (OSNAP): BẬT" : "Bắt điểm (OSNAP): TẮT"
                    } label: {
                        Image(systemName: vm.snapEnabled ? "scope" : "circle.dotted")
                            .foregroundColor(vm.snapEnabled ? .green : .secondary)
                    }
                    Menu {
                        ForEach(BasemapOption.allCases) { opt in
                            Button(opt.rawValue) { vm.basemap = opt }
                        }
                    } label: { Image(systemName: "map") }

                    Button { showLayers = true } label: { Image(systemName: "square.3.layers.3d") }
                    Button { showVN2000 = true } label: { Image(systemName: "globe.asia.australia") }
                    Button { showExport = true } label: { Image(systemName: "square.and.arrow.up") }
                }
            }
            .sheet(isPresented: $showLayers) { LayerManagerSheet(vm: vm) }
            .sheet(isPresented: $showVN2000) { VN2000ConverterSheet(vm: vm) }
            .sheet(isPresented: $showProjects) { ProjectManagerSheet(vm: vm) }
            .sheet(isPresented: $showExport) { ExportSheet(vm: vm) }
        }
    }

    private var currentMapStyle: MapStyle {
        switch vm.basemap {
        case .satellite: return .imagery
        case .hybrid: return .hybrid
        default: return .standard
        }
    }

    private func drawGrid(in context: GraphicsContext, size: CGSize) {
        guard vm.basemap == .none else { return }
        let step = 40.0 * vm.canvasScale
        guard step >= 10 else { return }
        var path = Path()
        let startX = vm.canvasOffset.width.truncatingRemainder(dividingBy: step)
        let startY = vm.canvasOffset.height.truncatingRemainder(dividingBy: step)
        var x = startX
        while x < size.width {
            path.move(to: CGPoint(x: x, y: 0)); path.addLine(to: CGPoint(x: x, y: size.height))
            x += step
        }
        var y = startY
        while y < size.height {
            path.move(to: CGPoint(x: 0, y: y)); path.addLine(to: CGPoint(x: size.width, y: y))
            y += step
        }
        context.stroke(path, with: .color(.white.opacity(0.08)), lineWidth: 1)
    }

    private func drawEntities(in context: GraphicsContext) {
        let layerMap = Dictionary(uniqueKeysWithValues: vm.currentProject.layers.map { ($0.id, $0) })
        for entity in vm.currentProject.entities {
            guard let layer = layerMap[entity.layerId], layer.isVisible else { continue }
            let color = Color(hex: layer.colorHex)
            let pts = entity.points.map { vm.worldToScreen($0) }

            switch entity.kind {
            case .point:
                if let p = pts.first {
                    context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(color))
                    context.draw(Text(entity.label).font(.caption2).foregroundColor(color), at: CGPoint(x: p.x + 14, y: p.y - 10))
                }
            case .line:
                if pts.count >= 2 {
                    var path = Path(); path.move(to: pts[0]); path.addLine(to: pts[1])
                    context.stroke(path, with: .color(color), lineWidth: layer.lineWidth)
                }
            case .polyline, .polygon:
                if pts.count >= 2 {
                    var path = Path(); path.move(to: pts[0])
                    for p in pts.dropFirst() { path.addLine(to: p) }
                    if entity.kind == .polygon {
                        path.closeSubpath()
                        context.fill(path, with: .color(color.opacity(0.2)))
                    }
                    context.stroke(path, with: .color(color), lineWidth: layer.lineWidth)
                }
            case .rectangle:
                if pts.count >= 2 {
                    let rect = CGRect(x: min(pts[0].x, pts[1].x), y: min(pts[0].y, pts[1].y),
                                      width: abs(pts[1].x - pts[0].x), height: abs(pts[1].y - pts[0].y))
                    context.stroke(Path(rect), with: .color(color), lineWidth: layer.lineWidth)
                }
            case .circle:
                if pts.count >= 2 {
                    let r = hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y)
                    context.stroke(Path(ellipseIn: CGRect(x: pts[0].x - r, y: pts[0].y - r, width: r * 2, height: r * 2)), with: .color(color), lineWidth: layer.lineWidth)
                }
            case .text:
                if let p = pts.first {
                    context.draw(Text(entity.label).font(.body.bold()).foregroundColor(color), at: p)
                }
            }
        }
    }

    private func drawDraft(in context: GraphicsContext) {
        let pts = vm.draftPoints.map { vm.worldToScreen($0) }
        guard !pts.isEmpty else { return }
        var path = Path(); path.move(to: pts[0])
        for p in pts.dropFirst() { path.addLine(to: p) }
        context.stroke(path, with: .color(.yellow), style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
        for p in pts {
            context.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(.yellow))
        }
    }
}
