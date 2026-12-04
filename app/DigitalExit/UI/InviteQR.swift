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
    static let logoModules: CGFloat = 57.66 / (195.455 / 25)
    static let moduleRadius: CGFloat = 0.28
    static let expiryTicks = 43
    static let displaySide: CGFloat = 215
    static let matrixSide: CGFloat = 195.455
    static let quietSide = matrixSide / CGFloat(size) * CGFloat(quietModules)
    static let renderedSide = matrixSide + quietSide * 2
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

struct InviteQRView: View {
    let code: String
    var body: some View {
        if let matrix = try? InviteQR.modules(code) {
            Canvas { context, size in
                let unit = size.width / CGFloat(InviteQR.size)
                let finders = [(0, 0), (InviteQR.size - 7, 0), (0, InviteQR.size - 7)]
                for y in 0..<InviteQR.size { for x in 0..<InviteQR.size where matrix[y][x] {
                    if finders.contains(where: { x >= $0.0 && x < $0.0 + 7 && y >= $0.1 && y < $0.1 + 7 }) { continue }
                    let rect = CGRect(x: CGFloat(x)*unit, y: CGFloat(y)*unit, width: unit, height: unit)
                    let radius = unit * InviteQR.moduleRadius
                    var path = Path(roundedRect: rect, cornerRadius: radius)
                    func filled(_ xx: Int, _ yy: Int) -> Bool { (0..<InviteQR.size).contains(xx) && (0..<InviteQR.size).contains(yy) && matrix[yy][xx] }
                    if filled(x-1, y) { path.addRect(CGRect(x: rect.minX, y: rect.minY, width: unit/2, height: unit)) }
                    if filled(x+1, y) { path.addRect(CGRect(x: rect.midX, y: rect.minY, width: unit/2, height: unit)) }
                    if filled(x, y-1) { path.addRect(CGRect(x: rect.minX, y: rect.minY, width: unit, height: unit/2)) }
                    if filled(x, y+1) { path.addRect(CGRect(x: rect.minX, y: rect.midY, width: unit, height: unit/2)) }
                    context.fill(path, with: .color(.white))
                } }
                for (x, y) in finders {
                    let outer = CGRect(x: CGFloat(x)*unit, y: CGFloat(y)*unit, width: 7*unit, height: 7*unit)
                    var ring = Path(roundedRect: outer, cornerRadius: unit)
                    ring.addRoundedRect(in: outer.insetBy(dx: unit, dy: unit), cornerSize: CGSize(width: unit * 0.7, height: unit * 0.7))
                    context.fill(ring, with: .color(.white), style: FillStyle(eoFill: true))
                    context.fill(Path(roundedRect: outer.insetBy(dx: 2*unit, dy: 2*unit), cornerRadius: unit * 0.5), with: .color(.white))
                }
            }.frame(width: InviteQR.matrixSide, height: InviteQR.matrixSide).padding(InviteQR.quietSide)
                .background(Color(red: 0, green: 175/255, blue: 107/255), in: .rect(cornerRadius: 22.477))
                .overlay { Image("invite-exit-rounded").resizable().scaledToFit().frame(width: InviteQR.matrixSide / CGFloat(InviteQR.size) * InviteQR.logoModules, height: InviteQR.matrixSide / CGFloat(InviteQR.size) * InviteQR.logoModules).background(.white, in: .rect(cornerRadius: 4)) }
                .scaleEffect(InviteQR.displaySide / InviteQR.renderedSide)
                .frame(width: InviteQR.displaySide, height: InviteQR.displaySide)
        }
    }
}

// 取得前の飾りは読み取れる招待を作らない。通信失敗時だけ再試行の背面に置く。
struct InviteQRPlaceholder: View {
    var body: some View {
        Canvas { context, size in
            let unit = size.width / CGFloat(InviteQR.size)
            for y in 0..<InviteQR.size { for x in 0..<InviteQR.size where (x * 3 + y * 7) % 5 < 3 {
                context.fill(Path(roundedRect: CGRect(x: CGFloat(x)*unit, y: CGFloat(y)*unit, width: unit, height: unit), cornerRadius: unit * InviteQR.moduleRadius), with: .color(.white))
            } }
        }.frame(width: InviteQR.matrixSide, height: InviteQR.matrixSide).padding(InviteQR.quietSide)
            .background(.gray, in: .rect(cornerRadius: 22.477))
            .overlay { Image("invite-exit-rounded").resizable().scaledToFit().frame(width: 57.66, height: 57.66).background(.white, in: .rect(cornerRadius: 4)) }
            .frame(width: InviteQR.displaySide, height: InviteQR.displaySide)
    }
}
struct InviteExpiryBar: View {
    let fraction: Double
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<InviteQR.expiryTicks, id: \.self) { index in
                Capsule().fill(Color(red: 0, green: 175/255, blue: 107/255).opacity(Double(index) / Double(InviteQR.expiryTicks) < fraction ? 1 : 0.15)).frame(width: 2, height: 12)
            }
        }.frame(width: InviteQR.displaySide).accessibilityHidden(true)
    }
}
