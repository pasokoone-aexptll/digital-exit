import SwiftUI
import MapKit

// 点列は地図座標で作り、操作中の投影と描画はMapKitに任せる。
struct MapBoundary {
    static let outerWidth: CGFloat = 8
    static let innerWidth: CGFloat = 4
    private(set) var coordinates: [CLLocationCoordinate2D] = []
    private(set) var revision = 0
    private(set) var cornerRadiusMeters = 0.0
    private var vertices: [GeoCoordinate] = []
    private var step: Int?

    mutating func update(_ vertices: [GeoCoordinate], distance: Double) {
        let step = Int((log(max(1, distance) / 600) / log(1.25)).rounded())
        guard vertices != self.vertices || step != self.step else { return }
        self.vertices = vertices; self.step = step; revision += 1
        guard vertices.count >= 3 else { coordinates = []; return }
        let projected = vertices.map { MKMapPoint($0.mapCoordinate) }
        let origin = projected[0]
        let local = projected.map { CGPoint(x: $0.x - origin.x, y: $0.y - origin.y) }
        // 拡大するほど地上の角半径を小さくする。更新はカメラが止まった時だけ。
        cornerRadiusMeters = min(3, pow(600 * pow(1.25, Double(step)) / 1000, 2))
        let radius = cornerRadiusMeters * MKMapPointsPerMeterAtLatitude(origin.coordinate.latitude)
        var result: [MKMapPoint] = []
        for i in local.indices {
            let v = local[i], a = local[(i + local.count - 1) % local.count], b = local[(i + 1) % local.count]
            let da = hypot(a.x-v.x, a.y-v.y), db = hypot(b.x-v.x, b.y-v.y)
            guard da > 0, db > 0 else { continue }
            let trim = min(radius, min(da, db) / 4)
            let start = CGPoint(x: v.x+(a.x-v.x)*trim/da, y: v.y+(a.y-v.y)*trim/da)
            let end = CGPoint(x: v.x+(b.x-v.x)*trim/db, y: v.y+(b.y-v.y)*trim/db)
            for sample in 0...8 {
                let t = Double(sample)/8, u = 1-t
                result.append(MKMapPoint(x: origin.x+u*u*start.x+2*u*t*v.x+t*t*end.x,
                                         y: origin.y+u*u*start.y+2*u*t*v.y+t*t*end.y))
            }
        }
        if let first = result.first { result.append(first) }
        coordinates = result.map(\.coordinate)
    }
}
