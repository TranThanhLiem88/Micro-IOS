import Foundation

struct VN2000Meridian: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let centralMeridian: Double
}

struct VN2000Coordinate {
    let xNorthing: Double // X (Bắc)
    let yEasting: Double  // Y (Đông)
    let height: Double
}

struct WGS84Coordinate {
    let latitude: Double
    let longitude: Double
    let height: Double
}

/// Bộ chuyển đổi chuẩn VN-2000 <-> WGS-84 theo Quyết định 05/2007/QĐ-BTNMT (7 tham số Helmert + phép chiếu UTM/TM)
enum VN2000Converter {
    static let a: Double = 6378137.0
    static let f: Double = 1.0 / 298.257223563
    static let e2: Double = 2.0 * f - f * f
    static let ePrime2: Double = e2 / (1.0 - e2)

    // 7 tham số Helmert chuẩn VN-2000 -> WGS-84 (Bộ TN&MT)
    static let dX: Double = -191.90441429
    static let dY: Double = -39.30318279
    static let dZ: Double = -111.45032835
    static let arcsec: Double = .pi / (180.0 * 3600.0)
    static let rx: Double = -0.00928836 * arcsec
    static let ry: Double =  0.01975479 * arcsec
    static let rz: Double = -0.00427372 * arcsec
    static let ds: Double =  0.252906278e-6

    static let vietnamMeridians: [VN2000Meridian] = [
        VN2000Meridian(name: "Sơn La (104°00')", centralMeridian: 104.0),
        VN2000Meridian(name: "Điện Biên / Lai Châu (103°00')", centralMeridian: 103.0),
        VN2000Meridian(name: "Lào Cai / Yên Bái (104°45')", centralMeridian: 104.75),
        VN2000Meridian(name: "Hà Nội / Bắc Ninh / Hải Phòng (105°00')", centralMeridian: 105.0),
        VN2000Meridian(name: "Hòa Bình / Phú Thọ / Nghệ An (104°45')", centralMeridian: 104.75),
        VN2000Meridian(name: "Quảng Ninh / Lạng Sơn (107°15')", centralMeridian: 107.25),
        VN2000Meridian(name: "Đà Nẵng / Quảng Nam (107°45')", centralMeridian: 107.75),
        VN2000Meridian(name: "Đắk Lắk / Gia Lai (108°30')", centralMeridian: 108.5),
        VN2000Meridian(name: "TP.HCM / Đồng Nai / Bình Dương (105°45')", centralMeridian: 105.75),
        VN2000Meridian(name: "Cần Thơ / Đồng Tháp / An Giang (105°00')", centralMeridian: 105.0),
        VN2000Meridian(name: "Múi 6° - Múi 48 (105°00')", centralMeridian: 105.0),
        VN2000Meridian(name: "Múi 6° - Múi 49 (111°00')", centralMeridian: 111.0)
    ]

    static func wgs84ToVN2000(latDeg: Double, lonDeg: Double, h: Double = 0.0, centralMeridianDeg: Double, isZone3: Bool = true) -> VN2000Coordinate {
        let k0 = isZone3 ? 0.9999 : 0.9996
        let lat = latDeg * .pi / 180.0
        let lon = lonDeg * .pi / 180.0
        let sinLat = sin(lat), cosLat = cos(lat)
        let sinLon = sin(lon), cosLon = cos(lon)
        let N = a / sqrt(1.0 - e2 * sinLat * sinLat)

        let Xw = (N + h) * cosLat * cosLon
        let Yw = (N + h) * cosLat * sinLon
        let Zw = (N * (1.0 - e2) + h) * sinLat

        let s = 1.0 / (1.0 + ds)
        let tx = Xw - dX, ty = Yw - dY, tz = Zw - dZ
        let Xv = s * (tx + rz * ty - ry * tz)
        let Yv = s * (-rz * tx + ty + rx * tz)
        let Zv = s * (ry * tx - rx * ty + tz)

        let p = hypot(Xv, Yv)
        let lonV = atan2(Yv, Xv)
        var latV = atan2(Zv, p * (1.0 - e2))
        for _ in 0..<10 {
            let Nv = a / sqrt(1.0 - e2 * sin(latV) * sin(latV))
            latV = atan2(Zv + e2 * Nv * sin(latV), p)
        }
        let Nv = a / sqrt(1.0 - e2 * sin(latV) * sin(latV))
        let hV = p / cos(latV) - Nv

        let L0 = centralMeridianDeg * .pi / 180.0
        let t = tan(latV)
        let T = t * t
        let C = ePrime2 * cos(latV) * cos(latV)
        let A = (lonV - L0) * cos(latV)

        let M = a * (
            (1.0 - e2 / 4.0 - 3.0 * pow(e2, 2) / 64.0 - 5.0 * pow(e2, 3) / 256.0) * latV
            - (3.0 * e2 / 8.0 + 3.0 * pow(e2, 2) / 32.0 + 45.0 * pow(e2, 3) / 1024.0) * sin(2.0 * latV)
            + (15.0 * pow(e2, 2) / 256.0 + 45.0 * pow(e2, 3) / 1024.0) * sin(4.0 * latV)
            - (35.0 * pow(e2, 3) / 3072.0) * sin(6.0 * latV)
        )

        let easting = 500000.0 + k0 * Nv * (
            A + (1.0 - T + C) * pow(A, 3) / 6.0
            + (5.0 - 18.0 * T + T * T + 72.0 * C - 58.0 * ePrime2) * pow(A, 5) / 120.0
        )
        let northing = k0 * (
            M + Nv * t * (
                A * A / 2.0
                + (5.0 - T + 9.0 * C + 4.0 * C * C) * pow(A, 4) / 24.0
                + (61.0 - 58.0 * T + T * T + 600.0 * C - 330.0 * ePrime2) * pow(A, 6) / 720.0
            )
        )
        return VN2000Coordinate(xNorthing: northing, yEasting: easting, height: hV)
    }

    static func vn2000ToWGS84(xNorthing: Double, yEasting: Double, h: Double = 0.0, centralMeridianDeg: Double, isZone3: Bool = true) -> WGS84Coordinate {
        let k0 = isZone3 ? 0.9999 : 0.9996
        let e1 = (1.0 - sqrt(1.0 - e2)) / (1.0 + sqrt(1.0 - e2))

        let x = yEasting - 500000.0
        let y = xNorthing
        let M = y / k0
        let mu = M / (a * (1.0 - e2 / 4.0 - 3.0 * pow(e2, 2) / 64.0 - 5.0 * pow(e2, 3) / 256.0))

        let phi1 = mu
            + (3.0 * e1 / 2.0 - 27.0 * pow(e1, 3) / 32.0) * sin(2.0 * mu)
            + (21.0 * pow(e1, 2) / 16.0 - 55.0 * pow(e1, 4) / 32.0) * sin(4.0 * mu)
            + (151.0 * pow(e1, 3) / 96.0) * sin(6.0 * mu)
            + (1097.0 * pow(e1, 4) / 512.0) * sin(8.0 * mu)

        let sin1 = sin(phi1), cos1 = cos(phi1), tan1 = tan(phi1)
        let C1 = ePrime2 * cos1 * cos1
        let T1 = tan1 * tan1
        let N1 = a / sqrt(1.0 - e2 * sin1 * sin1)
        let R1 = a * (1.0 - e2) / pow(1.0 - e2 * sin1 * sin1, 1.5)
        let D = x / (N1 * k0)

        let latV = phi1 - (N1 * tan1 / R1) * (
            D * D / 2.0
            - (5.0 + 3.0 * T1 + 10.0 * C1 - 4.0 * C1 * C1 - 9.0 * ePrime2) * pow(D, 4) / 24.0
            + (61.0 + 90.0 * T1 + 298.0 * C1 + 45.0 * T1 * T1 - 252.0 * ePrime2 - 3.0 * C1 * C1) * pow(D, 6) / 720.0
        )
        let lonV = (centralMeridianDeg * .pi / 180.0) + (
            D
            - (1.0 + 2.0 * T1 + C1) * pow(D, 3) / 6.0
            + (5.0 - 2.0 * C1 + 28.0 * T1 - 3.0 * C1 * C1 + 8.0 * ePrime2 + 24.0 * T1 * T1) * pow(D, 5) / 120.0
        ) / cos1

        let Nv = a / sqrt(1.0 - e2 * sin(latV) * sin(latV))
        let Xv = (Nv + h) * cos(latV) * cos(lonV)
        let Yv = (Nv + h) * cos(latV) * sin(lonV)
        let Zv = (Nv * (1.0 - e2) + h) * sin(latV)

        let Xw = dX + (1.0 + ds) * (Xv - rz * Yv + ry * Zv)
        let Yw = dY + (1.0 + ds) * (rz * Xv + Yv - rx * Zv)
        let Zw = dZ + (1.0 + ds) * (-ry * Xv + rx * Yv + Zv)

        let p = hypot(Xw, Yw)
        let lonW = atan2(Yw, Xw)
        var latW = atan2(Zw, p * (1.0 - e2))
        for _ in 0..<10 {
            let Nw = a / sqrt(1.0 - e2 * sin(latW) * sin(latW))
            latW = atan2(Zw + e2 * Nw * sin(latW), p)
        }
        let Nw = a / sqrt(1.0 - e2 * sin(latW) * sin(latW))
        let hW = p / cos(latW) - Nw
        return WGS84Coordinate(latitude: latW * 180.0 / .pi, longitude: lonW * 180.0 / .pi, height: hW)
    }
}
