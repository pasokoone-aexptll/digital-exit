import SwiftUI
import MapKit

// 視点は表示データと独立。再取得・ラベルの更新で自動フィットに戻さない。
struct MapViewport {
    static let pitch = 55.0
    static let locateDistance = 350.0
    static let pinDistance = 600.0
    static let focusAnimation = Animation.smooth(duration: 0.6)
    var position: MapCameraPosition = .automatic
    private(set) var initialized = false
    private(set) var current: MapCamera?
    private(set) var targetDistance = 0.0

    // タブを切り替えて地図を作り直しても、前の視点から始める（日本全体からのズームを毎回しない。オーナーの指示 2026-12-08）。
    @MainActor static var memory: (street: String, camera: MapCamera)?
    @MainActor static func remembered() -> MapViewport {
        var viewport = MapViewport()
        if let camera = memory?.camera { viewport.position = .camera(camera); viewport.current = camera; viewport.initialized = true; viewport.targetDistance = camera.distance }
        return viewport
    }
    mutating func forget() { initialized = false; current = nil; position = .automatic }
    mutating func initialize(_ coordinates: [GeoCoordinate]) {
        guard !initialized, let first = coordinates.first else { return }
        if position.positionedByUser { initialized = true; return }
        let p = MKMapPoint(first.mapCoordinate)
        let rect = coordinates.dropFirst().reduce(MKMapRect(origin: p, size: .init(width: 0, height: 0))) {
            $0.union(MKMapRect(origin: MKMapPoint($1.mapCoordinate), size: .init(width: 0, height: 0)))
        }
        let center = MKMapPoint(x: rect.midX, y: rect.midY).coordinate
        let meters = max(rect.width, rect.height) * MKMetersPerMapPointAtLatitude(center.latitude)
        focus(center, distance: max(700, meters * 4.5))
    }
    mutating func observe(_ camera: MapCamera) -> Bool {
        if let current,
           abs(current.centerCoordinate.latitude - camera.centerCoordinate.latitude) < 1e-8,
           abs(current.centerCoordinate.longitude - camera.centerCoordinate.longitude) < 1e-8,
           abs(current.distance - camera.distance) < 0.01,
           abs(current.heading - camera.heading) < 0.001,
           abs(current.pitch - camera.pitch) < 0.001 { return false }
        current = camera
        return true
    }
    mutating func focus(_ point: CLLocationCoordinate2D, distance: Double) {
        initialized = true
        targetDistance = distance
        position = .camera(MapCamera(centerCoordinate: point, distance: distance,
                                     heading: current?.heading ?? 0, pitch: Self.pitch))
    }
}

// 条件でcontentの型を切り替えると、その内側のMapまで再生成される。
struct MapStateIdentifier: ViewModifier {
    let identifier: String?
    func body(content: Content) -> some View {
        content.overlay(alignment: .topLeading) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--ui-testing"), let identifier {
                Color.clear.frame(width: 1, height: 1).accessibilityElement()
                    .accessibilityIdentifier(identifier).accessibilityLabel(identifier)
                    .allowsHitTesting(false)
            }
            #endif
        }
    }
}

// 再取得で配列の順序が変わっても同じPINのViewを保つ。
extension JSONValue {
    var mapPinIdentity: String { self["id"].string ?? "" }
}
