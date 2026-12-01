import Foundation

// spec/03 §1-3・§1-4・§1-10 の位置の数。
enum LocationRules {
    static let maximumAge: TimeInterval = 120
    static let outsideConfirmation: TimeInterval = 30
    static let outsideReset: TimeInterval = 120
    static let pointAccuracy: Double = 30
    static let movement: Double = 20
    static let grid: Double = 10
    static let pointInterval: TimeInterval = 30
    static let heartbeatInterval: TimeInterval = 180
    static let noLocation: TimeInterval = 60
    static let locateAge: TimeInterval = 15
    static let locateTimeout: TimeInterval = 20
    static let visitDuration: TimeInterval = 3 * 60 * 60
    static let centralLongitude = 139.8333333
    static let originLatitude = 36.0
    static let scale = 0.9999
}

struct GeoCoordinate: Sendable, Equatable {
    let latitude: Double
    let longitude: Double
    var valid: Bool { latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) && (-180...180).contains(longitude) }
}
struct PlanePoint: Sendable, Equatable {
    let x: Double
    let y: Double
    func distance(to other: Self) -> Double { hypot(x - other.x, y - other.y) }
    var gridCenter: Self {
        let step = LocationRules.grid
        return Self(x: floor(x / step) * step + step / 2, y: floor(y / step) * step + step / 2)
    }
}
struct LocationSample: Sendable {
    let coordinate: GeoCoordinate
    let measuredAt: Date
    let accuracy: Double
}

// WGS84 の横メルカトル。Krüger の n の6次級数。x は東、y は北。
enum StreetProjection {
    static func project(_ coordinate: GeoCoordinate) -> PlanePoint {
        let a = 6378137.0, f = 1 / 298.257223563
        let n = f / (2 - f), e = sqrt(f * (2 - f))
        let n2 = n*n, n3 = n*n*n, n4 = pow(n, 4), n5 = pow(n, 5), n6 = pow(n, 6)
        let radius = a / (1+n) * (1+n2/4+n4/64+n6/256)
        let alpha = [
            n/2 - 2*n2/3 + 5*n3/16 + 41*n4/180 - 127*n5/288 + 7891*n6/37800,
            13*n2/48 - 3*n3/5 + 557*n4/1440 + 281*n5/630 - 1983433*n6/1935360,
            61*n3/240 - 103*n4/140 + 15061*n5/26880 + 167603*n6/181440,
            49561*n4/161280 - 179*n5/168 + 6601661*n6/7257600,
            34729*n5/80640 - 3418889*n6/1995840,
            212378941*n6/319334400]
        func conformal(_ latitude: Double, _ delta: Double) -> PlanePoint {
            let phi = latitude * .pi / 180, lambda = delta * .pi / 180
            let tau = tan(phi)
            let sigma = sinh(e * atanh(e * tau / hypot(1, tau)))
            let t = tau * hypot(1, sigma) - sigma * hypot(1, tau)
            let xi = atan2(t, cos(lambda)), eta = asinh(sin(lambda) / hypot(t, cos(lambda)))
            var north = xi, east = eta
            for (index, coefficient) in alpha.enumerated() {
                let j = Double(2 * (index + 1))
                north += coefficient * sin(j * xi) * cosh(j * eta)
                east += coefficient * cos(j * xi) * sinh(j * eta)
            }
            return PlanePoint(x: east, y: north)
        }
        let p = conformal(coordinate.latitude, coordinate.longitude - LocationRules.centralLongitude)
        let origin = conformal(LocationRules.originLatitude, 0)
        return PlanePoint(x: LocationRules.scale * radius * p.x, y: LocationRules.scale * radius * (p.y - origin.y))
    }
}

enum LocationVerdict: String, Sendable { case inside, outside, uncertain }
struct StreetArea: Sendable {
    let version: Int
    let vertices: [GeoCoordinate]
    let polygon: [PlanePoint]
    init(version: Int, vertices: [GeoCoordinate]) throws {
        guard vertices.count >= 3, vertices.allSatisfy(\.valid) else { throw ClientFailure.invalidResponse }
        self.version = version; self.vertices = vertices; polygon = vertices.map(StreetProjection.project)
        guard polygon.allSatisfy({ $0.x.isFinite && $0.y.isFinite }) else { throw ClientFailure.invalidResponse }
    }
    init(response: JSONValue) throws {
        guard let version = response["area_version"].number, case .array(let entries) = response["area"] else { throw ClientFailure.invalidResponse }
        let vertices = try entries.map { entry in
            guard let lat = entry["lat"].number, let lon = entry["lon"].number else { throw ClientFailure.invalidResponse }
            return GeoCoordinate(latitude: lat, longitude: lon)
        }
        try self.init(version: Int(version), vertices: vertices)
    }
    var reviewCoordinate: GeoCoordinate {
        GeoCoordinate(latitude: vertices.map(\.latitude).reduce(0,+) / Double(vertices.count),
                      longitude: vertices.map(\.longitude).reduce(0,+) / Double(vertices.count))
    }
    static func signedDistance(_ point: PlanePoint, polygon: [PlanePoint]) -> Double {
        var inside = false, nearest = Double.infinity
        for i in polygon.indices {
            let a = polygon[i], b = polygon[(i + 1) % polygon.count]
            let dx = b.x-a.x, dy = b.y-a.y, length = dx*dx+dy*dy
            let t = length == 0 ? 0 : max(0, min(1, ((point.x-a.x)*dx+(point.y-a.y)*dy)/length))
            nearest = min(nearest, point.distance(to: PlanePoint(x: a.x+t*dx, y: a.y+t*dy)))
            if (a.y > point.y) != (b.y > point.y), point.x < (b.x-a.x)*(point.y-a.y)/(b.y-a.y)+a.x { inside.toggle() }
        }
        return inside ? nearest : -nearest
    }
    static func verdict(distance: Double, accuracy: Double) -> LocationVerdict {
        if distance > accuracy { return .inside }
        if distance < -accuracy { return .outside }
        return .uncertain
    }
}

struct OutsideConfirmation: Sendable {
    private(set) var first: Date?
    mutating func accept(_ verdict: LocationVerdict, at time: Date) -> Bool {
        if verdict == .inside { first = nil }
        guard verdict == .outside else { return false }
        guard let first, time.timeIntervalSince(first) <= LocationRules.outsideReset else { self.first = time; return false }
        return time.timeIntervalSince(first) >= LocationRules.outsideConfirmation
    }
}

// 比較は丸める前の位置と、最後に決めた格子の中心で行う。
enum PresencePoint {
    static func choose(current: PlanePoint?, position: PlanePoint, accuracy: Double) -> PlanePoint? {
        guard accuracy <= LocationRules.pointAccuracy, current.map({ position.distance(to: $0) > LocationRules.movement }) ?? true else { return current }
        return position.gridCenter
    }
}
