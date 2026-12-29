import SwiftUI

struct VN2000ConverterSheet: View {
    @ObservedObject var vm: CADViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var selectedMeridian = VN2000Converter.vietnamMeridians[0]
    @State private var isZone3 = true
    @State private var latText = "21.325600"
    @State private var lonText = "103.918800"
    @State private var xText = "2359000.231"
    @State private var yText = "491381.621"
    @State private var pointLabel = "Mốc 01"

    var body: some View {
        NavigationStack {
            Form {
                Section("Hệ quy chiếu VN-2000") {
                    Picker("Kinh tuyến trục", selection: $selectedMeridian) {
                        ForEach(VN2000Converter.vietnamMeridians) { m in
                            Text(m.name).tag(m)
                        }
                    }
                    Picker("Múi chiếu", selection: $isZone3) {
                        Text("Múi 3° (k₀=0.9999)").tag(true)
                        Text("Múi 6° (k₀=0.9996)").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                Section("WGS-84 (GPS Kinh/Vĩ độ)") {
                    HStack { Text("Vĩ độ (Lat)"); TextField("21.3256", text: $latText).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    HStack { Text("Kinh độ (Lon)"); TextField("103.9188", text: $lonText).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    Button("Chuyển WGS-84 → VN-2000") {
                        if let lat = Double(latText), let lon = Double(lonText) {
                            let res = VN2000Converter.wgs84ToVN2000(latDeg: lat, lonDeg: lon, centralMeridianDeg: selectedMeridian.centralMeridian, isZone3: isZone3)
                            xText = String(format: "%.3f", res.xNorthing)
                            yText = String(format: "%.3f", res.yEasting)
                        }
                    }
                }

                Section("VN-2000 (Tọa độ phẳng mét)") {
                    HStack { Text("X (Bắc)"); TextField("X", text: $xText).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    HStack { Text("Y (Đông)"); TextField("Y", text: $yText).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
                    Button("Chuyển VN-2000 → WGS-84") {
                        if let x = Double(xText), let y = Double(yText) {
                            let res = VN2000Converter.vn2000ToWGS84(xNorthing: x, yEasting: y, centralMeridianDeg: selectedMeridian.centralMeridian, isZone3: isZone3)
                            latText = String(format: "%.7f", res.latitude)
                            lonText = String(format: "%.7f", res.longitude)
                        }
                    }
                }

                Section("Cắm điểm lên bản vẽ CAD") {
                    TextField("Tên mốc", text: $pointLabel)
                    Button("Cắm điểm tọa độ (X, Y) vào bản vẽ") {
                        if let x = Double(xText), let y = Double(yText) {
                            vm.addPointByCoordinates(x: y.truncatingRemainder(dividingBy: 1000), y: x.truncatingRemainder(dividingBy: 1000), label: pointLabel)
                            dismiss()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
            .navigationTitle("Chuyển đổi VN-2000 ↔ WGS-84")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Đóng") { dismiss() } } }
        }
    }
}

struct LayerManagerSheet: View {
    @ObservedObject var vm: CADViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var newHex = "#FF5252"
    let palette = ["#00E5FF", "#FFD600", "#FF5252", "#69F0AE", "#E040FB", "#FFFFFF"]

    var body: some View {
        NavigationStack {
            List {
                Section("Danh sách lớp") {
                    ForEach(vm.currentProject.layers) { layer in
                        HStack {
                            Circle().fill(Color(hex: layer.colorHex)).frame(width: 14, height: 14)
                            Text(layer.name).fontWeight(vm.activeLayerId == layer.id ? .bold : .regular)
                            Spacer()
                            Button { vm.toggleLayerVisibility(layer.id) } label: {
                                Image(systemName: layer.isVisible ? "eye" : "eye.slash")
                            }.buttonStyle(.borderless)
                            Button { vm.toggleLayerLock(layer.id) } label: {
                                Image(systemName: layer.isLocked ? "lock.fill" : "lock.open")
                            }.buttonStyle(.borderless)
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { vm.activeLayerId = layer.id }
                    }
                }
                Section("Thêm lớp mới") {
                    TextField("Tên lớp (VD: Ranh thửa)", text: $newName)
                    HStack {
                        ForEach(palette, id: \.self) { hex in
                            Circle().fill(Color(hex: hex)).frame(width: 26, height: 26)
                                .overlay(Circle().stroke(Color.primary, lineWidth: newHex == hex ? 2 : 0))
                                .onTapGesture { newHex = hex }
                        }
                    }
                    Button("Thêm lớp") {
                        guard !newName.isEmpty else { return }
                        vm.addLayer(name: newName, colorHex: newHex)
                        newName = ""
                    }
                }
            }
            .navigationTitle("Quản lý Lớp (Layer)")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Đóng") { dismiss() } } }
        }
    }
}

struct ProjectManagerSheet: View {
    @ObservedObject var vm: CADViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var newProjectName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("Hồ sơ dự án (Lưu cục bộ)") {
                    ForEach(Array(vm.projects.enumerated()), id: \.element.id) { idx, proj in
                        Button {
                            vm.currentProjectIndex = idx
                            vm.activeLayerId = proj.layers.first?.id ?? vm.activeLayerId
                            dismiss()
                        } label: {
                            HStack {
                                Text(proj.name)
                                Spacer()
                                if idx == vm.currentProjectIndex {
                                    Image(systemName: "checkmark").foregroundColor(.blue)
                                }
                            }
                        }
                    }
                }
                Section("Tạo dự án mới") {
                    TextField("Tên dự án mới", text: $newProjectName)
                    Button("Tạo & Mở") {
                        guard !newProjectName.isEmpty else { return }
                        vm.createProject(name: newProjectName)
                        newProjectName = ""
                        dismiss()
                    }
                }
            }
            .navigationTitle("Quản lý Dự án")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Đóng") { dismiss() } } }
        }
    }
}

struct ExportSheet: View {
    @ObservedObject var vm: CADViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Xuất bản vẽ (Không watermark, không giới hạn)") {
                    if let dxfURL = DXFExporter.export(project: vm.currentProject) {
                        ShareLink(item: dxfURL) {
                            Label("Xuất tệp AutoCAD (.DXF)", systemImage: "doc.plaintext")
                        }
                    }
                    if let pngURL = PNGExporter.export(project: vm.currentProject) {
                        ShareLink(item: pngURL) {
                            Label("Xuất ảnh bản vẽ độ phân giải cao (.PNG)", systemImage: "photo")
                        }
                    }
                }
            }
            .navigationTitle("Xuất tệp")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Đóng") { dismiss() } } }
        }
    }
}
