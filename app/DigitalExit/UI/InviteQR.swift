import SwiftUI

// spec/00: Alphanumeric、Version 2、H。構造・RS は Project Nayuki の
// QR Code generator (MIT) をこの固定形式に限定して移植。ライセンスは ThirdPartyNotices。
enum InviteQR {
    static let version = 2
    static let size = 17 + 4 * version
    static let mode = 2
    static let correction = "H"
    static let dataCount = 16
    static let eccCount = 28
    static let mask = 0
    static let quietModules: CGFloat = 1.25
    static let logoWidth: CGFloat = 62
    static let logoHeight: CGFloat = 62
    static let centerSide: CGFloat = 48
    static let moduleRadius: CGFloat = 0.42
    static let expiryTicks = 35
    static let displaySide: CGFloat = 215
    static let matrixSide: CGFloat = 195.455
    static let quietSide = matrixSide / CGFloat(size) * CGFloat(quietModules)
    static let renderedSide = matrixSide + quietSide * 2
    static let green = Color(red: 0, green: 175/255, blue: 107/255)
    static let tickWidth: CGFloat = 4
    static let tickHeight: CGFloat = 18
    static let gaugeHeight: CGFloat = 28
    static let gaugeInset: CGFloat = 6

    // 有向の境界だけを残し、連結領域（穴を含む）の輪郭を一つの path にする。
    // 対角だけで接する頂点では右折を優先し、別の領域へ飛び移らない。
    struct Vertex: Hashable { let x: Int; let y: Int }
    struct Edge: Hashable { let start: Vertex; let end: Vertex; let direction: Int }
    static func contour(_ matrix: [[Bool]], unit: CGFloat) -> Path {
        let height = matrix.count, width = matrix.first?.count ?? 0
        func filled(_ x: Int, _ y: Int) -> Bool {
            (0..<width).contains(x) && (0..<height).contains(y) && matrix[y][x]
        }
        var edges = Set<Edge>()
        for y in 0..<height { for x in 0..<width where filled(x, y) {
            if !filled(x, y-1) { edges.insert(Edge(start: Vertex(x: x, y: y), end: Vertex(x: x+1, y: y), direction: 0)) }
            if !filled(x+1, y) { edges.insert(Edge(start: Vertex(x: x+1, y: y), end: Vertex(x: x+1, y: y+1), direction: 1)) }
            if !filled(x, y+1) { edges.insert(Edge(start: Vertex(x: x+1, y: y+1), end: Vertex(x: x, y: y+1), direction: 2)) }
            if !filled(x-1, y) { edges.insert(Edge(start: Vertex(x: x, y: y+1), end: Vertex(x: x, y: y), direction: 3)) }
        } }
        var path = Path()
        while let first = edges.first {
            var loop: [Vertex] = [], edge = first
            repeat {
                loop.append(edge.start); edges.remove(edge)
                if edge.end == first.start { break }
                let candidates = edges.filter { $0.start == edge.end }
                guard let next = [1, 0, 3, 2].compactMap({ turn in candidates.first { ($0.direction - edge.direction + 4) % 4 == turn } }).first else { break }
                edge = next
            } while true
            let corners = loop.indices.filter { i in
                let a = loop[(i + loop.count - 1) % loop.count], b = loop[i], c = loop[(i+1) % loop.count]
                return (b.x-a.x)*(c.y-b.y) != (b.y-a.y)*(c.x-b.x)
            }.map { CGPoint(x: CGFloat(loop[$0].x)*unit, y: CGFloat(loop[$0].y)*unit) }
            guard corners.count >= 3 else { continue }
            for i in corners.indices {
                let previous = corners[(i+corners.count-1) % corners.count], corner = corners[i], next = corners[(i+1) % corners.count]
                let radius = unit * moduleRadius
                let before = CGPoint(x: corner.x + (previous.x-corner.x) / max(abs(previous.x-corner.x), abs(previous.y-corner.y)) * radius,
                                     y: corner.y + (previous.y-corner.y) / max(abs(previous.x-corner.x), abs(previous.y-corner.y)) * radius)
                let after = CGPoint(x: corner.x + (next.x-corner.x) / max(abs(next.x-corner.x), abs(next.y-corner.y)) * radius,
                                    y: corner.y + (next.y-corner.y) / max(abs(next.x-corner.x), abs(next.y-corner.y)) * radius)
                if i == 0 { path.move(to: before) } else { path.addLine(to: before) }
                path.addQuadCurve(to: after, control: corner)
            }
            path.closeSubpath()
        }
        return path
    }
    static func tickOpacity(_ index: Int, fraction: Double) -> Double {
        let position = Double(index) / Double(expiryTicks - 1)
        let fade = min(1, max(0, (min(1, max(0, fraction)) - position) / 0.4))
        return 0.12 + 0.88 * fade
    }
    static func dataWords(_ code: String) throws -> [Int] {
        guard OnboardingRules.validInvite(code) else { throw APIError("invalid_input") }
        var bits: [Int] = []
        func append(_ value: Int, _ count: Int) { for i in (0..<count).reversed() { bits.append((value >> i) & 1) } }
        append(mode, 4); append(code.utf8.count, 9)
        let values = code.utf8.map { Int($0 <= 57 ? $0 - 48 : $0 - 65 + 10) }
        for i in stride(from: 0, to: values.count, by: 2) { append(values[i] * 45 + values[i + 1], 11) }
        append(0, 4)
        while bits.count % 8 != 0 { bits.append(0) }
        var data = stride(from: 0, to: bits.count, by: 8).map { start in bits[start..<start+8].reduce(0) { $0 * 2 + $1 } }
        var pad = 0
        while data.count < dataCount { data.append(pad % 2 == 0 ? 0xEC : 0x11); pad += 1 }
        return data
    }
    static func multiply(_ a: Int, _ b: Int) -> Int {
        var value = 0
        for i in (0..<8).reversed() { value = (value << 1) ^ ((value >> 7) * 0x11D); value ^= ((b >> i) & 1) * a }
        return value
    }
    static func modules(_ code: String) throws -> [[Bool]] {
        let data = try dataWords(code)
        var divisor = Array(repeating: 0, count: eccCount); divisor[eccCount-1] = 1
        var root = 1
        for _ in 0..<eccCount {
            for j in 0..<eccCount { divisor[j] = multiply(divisor[j], root); if j+1 < eccCount { divisor[j] ^= divisor[j+1] } }
            root = multiply(root, 2)
        }
        var ecc = Array(repeating: 0, count: eccCount)
        for byte in data {
            let factor = byte ^ ecc.removeFirst(); ecc.append(0)
            for j in 0..<eccCount { ecc[j] ^= multiply(divisor[j], factor) }
        }
        let words = data + ecc
        var grid = Array(repeating: Array(repeating: false, count: size), count: size)
        var reserved = grid
        func set(_ x: Int, _ y: Int, _ black: Bool) { grid[y][x] = black; reserved[y][x] = true }
        for i in 0..<size { set(6, i, i % 2 == 0); set(i, 6, i % 2 == 0) }
        for (x,y) in [(3,3),(size-4,3),(3,size-4)] {
            for dy in -4...4 { for dx in -4...4 {
                let xx = x+dx, yy = y+dy
                if (0..<size).contains(xx), (0..<size).contains(yy) { set(xx, yy, ![2,4].contains(max(abs(dx),abs(dy)))) }
            } }
        }
        for dy in -2...2 { for dx in -2...2 { set(size-7+dx, size-7+dy, max(abs(dx),abs(dy)) != 1) } }
        let format = (2 << 3) | mask
        var rem = format
        for _ in 0..<10 { rem = (rem << 1) ^ ((rem >> 9) * 0x537) }
        let formatBits = ((format << 10) | rem) ^ 0x5412
        func bit(_ i: Int) -> Bool { (formatBits >> i) & 1 != 0 }
        for i in 0..<6 { set(8, i, bit(i)) }
        set(8,7,bit(6)); set(8,8,bit(7)); set(7,8,bit(8))
        for i in 9..<15 { set(14-i,8,bit(i)) }
        for i in 0..<8 { set(size-1-i,8,bit(i)) }
        for i in 8..<15 { set(8,size-15+i,bit(i)) }
        set(8,size-8,true)
        var index = 0, right = size-1
        while right >= 1 {
            if right == 6 { right = 5 }
            for vertical in 0..<size { for j in 0..<2 {
                let x = right-j, y = ((right+1)&2) == 0 ? size-1-vertical : vertical
                if !reserved[y][x] {
                    let black = index < words.count*8 && ((words[index/8] >> (7-index%8)) & 1) != 0
                    grid[y][x] = black != ((x+y)%2 == 0); index += 1
                }
            } }
            right -= 2
        }
        return grid
    }
}

extension InviteQR {
    // チケットから開く招待の画面の赤：#FF4747 の 90%（オーナーの指示 2026-12-08）。
    static let pinkInk = Color(red: 1, green: 71/255, blue: 71/255).opacity(0.9)
}

struct InviteQRView: View {
    let code: String
    // チケットから開く招待の画面（ピンク）：白の模様、白に不透明度をかけたガラスの台、真ん中は白の角丸にピンクの丸（添付の画像 2026-12-08）。
    var glass = false
    private var matrixUnit: CGFloat { InviteQR.matrixSide / CGFloat(InviteQR.size) }
    var body: some View {
        if let matrix = try? InviteQR.modules(code) {
            Canvas { context, size in
                let unit = size.width / CGFloat(InviteQR.size)
                let finders = [(0, 0), (InviteQR.size - 7, 0), (0, InviteQR.size - 7)]
                var body = matrix
                for (x, y) in finders {
                    for yy in y..<y+7 { for xx in x..<x+7 { body[yy][xx] = false } }
                }
                let ink: Color = glass ? .white.opacity(0.75) : .white
                context.fill(InviteQR.contour(body, unit: unit), with: .color(ink), style: FillStyle(eoFill: true))
                for (x, y) in finders {
                    let outer = CGRect(x: CGFloat(x)*unit, y: CGFloat(y)*unit, width: 7*unit, height: 7*unit)
                    // 角の丸みは、モックの緑の背景の角と同じ連続曲線で、外 1.24・穴 0.92・中 0.68 モジュール。
                    var ring = Path(roundedRect: outer, cornerRadius: unit * 1.24, style: .continuous)
                    ring.addRoundedRect(in: outer.insetBy(dx: unit, dy: unit), cornerSize: CGSize(width: unit * 0.92, height: unit * 0.92), style: .continuous)
                    context.fill(ring, with: .color(ink), style: FillStyle(eoFill: true))
                    context.fill(Path(roundedRect: outer.insetBy(dx: 2*unit, dy: 2*unit), cornerRadius: unit * 0.68, style: .continuous), with: .color(ink))
                }
            }.frame(width: InviteQR.matrixSide, height: InviteQR.matrixSide).padding(InviteQR.quietSide)
                .background {
                    if glass {
                        // 台（Liquid Glass）は、使う側が QR の外に描く（拡大の中にガラスを入れない）。
                        Color.clear
                    } else { RoundedRectangle(cornerRadius: 22.477).fill(Color(red: 0, green: 175/255, blue: 107/255)) }
                }
                .overlay { Color.white.frame(width: InviteQR.logoWidth, height: InviteQR.logoHeight).clipShape(.rect(cornerRadius: glass ? 14 : matrixUnit * 1.24, style: .continuous))
                    .overlay { Image(glass ? "invite-center-pink" : "invite-center").resizable().scaledToFit().frame(width: InviteQR.centerSide, height: InviteQR.centerSide) } }
                .scaleEffect(InviteQR.displaySide / InviteQR.renderedSide)
                .frame(width: InviteQR.displaySide, height: InviteQR.displaySide)
        }
    }
}

struct InviteExpiryBar: View {
    let fraction: Double
    // チケットから開く招待の画面（ピンク）では、白い目盛りと 白に不透明度をかけたガラスの台にする。
    var glass = false
    var body: some View {
        if glass { glassBody } else { plainBody }
    }
    private var glassBody: some View { TickGauge(fraction: fraction, ink: InviteQR.pinkInk) }
    private var plainBody: some View {
        HStack(spacing: (InviteQR.displaySide - InviteQR.gaugeInset * 2 - CGFloat(InviteQR.expiryTicks) * InviteQR.tickWidth) / CGFloat(InviteQR.expiryTicks - 1)) {
            ForEach(0..<InviteQR.expiryTicks, id: \.self) { index in
                Capsule().fill((glass ? Color.white : InviteQR.green).opacity(InviteQR.tickOpacity(index, fraction: fraction)))
                    .frame(width: InviteQR.tickWidth, height: InviteQR.tickHeight)
            }
        }.frame(width: InviteQR.displaySide, height: InviteQR.gaugeHeight)
            .background {
                if glass {
                    Color.clear.glassSurface(.clear, in: .capsule)
                } else { RoundedRectangle(cornerRadius: 8).fill(.white) }
            }.accessibilityHidden(true)
    }
}

// 目盛りのゲージ（Liquid Glass の台、触ると伸びる）。残りの割合 fraction の左側が濃く、境は 0.4 の幅でぼける。
// 招待の画面（ピンク）とコードの再送（緑）で使う。
// 寸法は添付の画像（2026-12-08、2枚目）：台 219×28.5、目盛り 幅 3.3・高さ 17、左右の余白 10.6、219 の幅に 35 本。
struct TickGauge: View {
    let fraction: Double
    let ink: Color
    var width: CGFloat = 219
    static let height: CGFloat = 28.5
    static let inset: CGFloat = 10.6
    static let tick: CGFloat = 3.3
    // 幅が変わっても目盛りの間隔は変えない。
    private var count: Int { max(2, Int((CGFloat(InviteQR.expiryTicks) * width / 219).rounded())) }
    var body: some View {
        let count = count
        HStack(spacing: (width - Self.inset * 2 - CGFloat(count) * Self.tick) / CGFloat(count - 1)) {
            ForEach(0..<count, id: \.self) { index in
                Capsule().fill(ink.opacity(Self.opacity(index, count: count, fraction: fraction))).frame(width: Self.tick, height: 17)
            }
        }.frame(width: width, height: Self.height)
            .glassSurface(.clear.interactive(), in: .capsule).modifier(GlassTouch()).accessibilityHidden(true)
    }
    static func opacity(_ index: Int, count: Int, fraction: Double) -> Double {
        let position = Double(index) / Double(count - 1)
        let fade = min(1, max(0, (min(1, max(0, fraction)) - position) / 0.4))
        return 0.12 + 0.88 * fade
    }
}
