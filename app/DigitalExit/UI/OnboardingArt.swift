import SwiftUI
import UIKit

// オーナーの動画（design/mock/onboarding/video.mov）に合わせた、起動と認証の絵と文字。
// 位置と動きは動画から測った値（402×874 の画面）。文字の大きさ・色・書体だけ Figma から取る。

// 書体は SIL OFL 1.1。手を加えずに同梱する（ThirdPartyNotices）。
enum OnboardingFont {
    private static let registered: Void = {
        for name in ["font-kh-dot", "font-intern-regular", "font-intern-medium", "font-intern-semibold"] {
            guard let data = NSDataAsset(name: name)?.data, let provider = CGDataProvider(data: data as CFData),
                  let font = CGFont(provider) else { continue }
            CTFontManagerRegisterGraphicsFont(font, nil)
        }
    }()
    static func prepare() { _ = registered }
    static func dot(_ size: CGFloat) -> Font {
        _ = registered
        return .custom("KH-Dot-Kodenmachou-16-Ki", fixedSize: size)
    }
    static func intern(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        _ = registered
        let name = switch weight {
        case .semibold: "Intern-SemiBold"
        case .medium: "Intern-Medium"
        default: "Intern-Regular"
        }
        return .custom(name, fixedSize: size)
    }
}

// SVG の d（M L H V C Z と小文字）を Path にする。
enum SVGPath {
    static func path(_ d: String) -> Path {
        var path = Path()
        var tokens: [String] = []
        var number = ""
        func flush() { if !number.isEmpty { tokens.append(number); number = "" } }
        for character in d {
            if character.isLetter && character != "e" && character != "E" { flush(); tokens.append(String(character)) }
            else if character == "-" && !(number.last == "e" || number.last == "E") { flush(); number.append(character) }
            else if character == "." && number.contains(".") && !(number.contains("e") || number.contains("E")) { flush(); number.append(character) }
            else if character == " " || character == "," || character == "\n" { flush() }
            else { number.append(character) }
        }
        flush()
        var index = 0
        var command = "M"
        var current = CGPoint.zero
        var start = CGPoint.zero
        func next() -> CGFloat { defer { index += 1 }; return CGFloat(Double(tokens[index]) ?? 0) }
        while index < tokens.count {
            if let first = tokens[index].first, first.isLetter { command = tokens[index]; index += 1; if command == "Z" || command == "z" { path.closeSubpath(); current = start; continue } }
            guard index < tokens.count else { break }
            let relative = command == command.lowercased()
            let base = relative ? current : .zero
            switch command.uppercased() {
            case "M":
                current = CGPoint(x: base.x + next(), y: base.y + next()); start = current; path.move(to: current)
                command = relative ? "l" : "L"
            case "L": current = CGPoint(x: base.x + next(), y: base.y + next()); path.addLine(to: current)
            case "H": current.x = (relative ? current.x : 0) + next(); path.addLine(to: current)
            case "V": current.y = (relative ? current.y : 0) + next(); path.addLine(to: current)
            case "C":
                let c1 = CGPoint(x: base.x + next(), y: base.y + next())
                let c2 = CGPoint(x: base.x + next(), y: base.y + next())
                current = CGPoint(x: base.x + next(), y: base.y + next())
                path.addCurve(to: current, control1: c1, control2: c2)
            default: index += 1
            }
        }
        return path
    }
}

// 動画の時間の表から値を取る（間は直線でつなぐ）。
struct Keyframes {
    let points: [(CGFloat, CGFloat)]
    init(_ points: [(CGFloat, CGFloat)]) { self.points = points }
    func callAsFunction(_ time: CGFloat) -> CGFloat {
        guard let first = points.first, let last = points.last else { return 0 }
        if time <= first.0 { return first.1 }
        if time >= last.0 { return last.1 }
        for (a, b) in zip(points, points.dropFirst()) where time <= b.0 {
            return a.1 + (b.1 - a.1) * (time - a.0) / (b.0 - a.0)
        }
        return last.1
    }
}

// 非常口の絵：緑のドア、白い人、人の形が抜けた影（superassets/非常口.svg の人の形から作る）。
// 単位は 非常口.svg の 1。原点はドアの左上。
struct ExitSign: View, @preconcurrency Animatable {
    var unit: CGFloat
    // 左から現れる幅（0…1、足の先まで）。
    var reveal: CGFloat = 1
    var person: Double = 1
    // ようこそ以降は、人の左が透けていく（動画）。
    var fadedPerson = false
    // 走る人の横のずれ（ドアの幅で。-1.2 でドアの左へ出きる）。ずれている間はドアの四角で切る。
    var runner: CGFloat = 0
    // コードの画面の、左から入ってくる人（superassets/非常口から人が出る.svg）。-0.7 で見えない。
    var entering: CGFloat = -0.7
    // false：白い人を描かない（起動の広がりでは人を別に描く）。影の抜きは残す。
    var figure = true

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, Double>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(reveal, person), AnimatablePair(runner, entering)) }
        set { reveal = newValue.first.first; person = newValue.first.second; runner = newValue.second.first; entering = newValue.second.second }
    }

    static let door = CGSize(width: 55.878, height: 83.0439)
    static let reach: CGFloat = 66.564
    static let green = Color(red: 0, green: 175 / 255, blue: 107 / 255)
    static let shade = Color(red: 96 / 255, green: 201 / 255, blue: 162 / 255)
    private static let origin = CGAffineTransform(translationX: -23.5626, y: -7.98161)
    private static let outline: Path = {
        var path = Path(CGRect(origin: .zero, size: door))
        path.addPath(SVGPath.path("M79.4406 66.8211H80.5981C83.8186 66.8211 86.3943 68.7521 87.5519 71.5854L90.1266 78.4094H79.4406Z").applying(origin))
        return path
    }()
    static let figure: Path = SVGPath.path("M90.1266 78.4094L87.5519 71.5854C86.3943 68.7521 83.8186 66.8211 80.5981 66.8211H79.4406V7.98161H23.5626V40.5559H30.9015L39.2702 30.1262C40.9448 28.1962 43.5185 26.9068 46.3506 26.9068H64.2478C67.08 26.9068 69.5259 28.4506 70.8133 30.8986L76.0935 40.94C76.3509 41.3262 76.4786 41.8422 76.4786 42.4859C76.4786 44.2872 74.9338 45.832 73.1305 45.832C71.7144 45.832 70.6856 45.1894 70.0398 44.0307L65.2777 34.8895H57.5526L63.4744 49.6961L65.2777 68.6213H80.5971C83.0451 68.6213 84.9761 70.1672 85.8773 72.228L87.5508 76.605H61.2849C59.3559 76.605 57.6803 75.19 57.5526 73.2579L55.7493 56.6489L41.5885 86.0038C40.815 87.6784 39.0128 88.837 36.953 88.837H30.128L47.5103 52.9145L42.1045 39.3962L36.953 45.7053C35.6667 47.3799 33.4751 48.5375 31.1589 48.5375H23.5636V91.0255L35.6657 102.999H0V0H103V102.999H91.4118L79.4395 91.0255V78.4094H90.1266ZM41.9737 11.8437C45.9655 11.8437 49.3115 15.1919 49.3115 19.1827C49.3115 23.1745 45.9655 26.3929 41.9737 26.3929C37.9818 26.3929 34.7624 23.1745 34.7624 19.1827C34.7624 15.1919 37.9818 11.8437 41.9737 11.8437Z")
        .applying(origin).intersection(outline)
    // 非常口から人が出る.svg のドア（69…147.341 × 6…122.429）をこのドアへ合わせる。
    static let comer: Path = {
        var path = SVGPath.path("M102.958 75.4273L111.777 80.7265L115.499 82.7466C115.499 82.7466 120.598 86.2469 118 90.747C115.113 95.7467 109.999 92.7466 109.999 92.7466L106.01 90.3226L96.8822 84.8382C94.0987 83.1658 92.3014 80.1915 91.9654 77.2492L90.3328 65.9437L74.0702 78.2942L69.0065 134.037L60.8048 129.109C58.3295 127.622 57.0007 124.927 57.2811 122.356L61.4712 76.8351L47.3049 95.5031C45.7556 97.7339 42.7197 98.2254 40.4016 96.8326L8.8371 77.8667L14.0104 73.8124C16.5822 71.9852 20.0196 71.5209 22.9615 73.2885L41.3712 84.3502L57.2108 62.8973L75.0243 49.3702L65.7409 43.7922L53.414 51.3447C51.8009 52.2715 50.1002 52.3013 48.3985 51.2788C46.2314 49.9767 45.491 47.0038 46.7923 44.838C47.2574 44.0641 47.7836 43.5359 48.372 43.2574L61.9718 34.9967C65.2875 32.9828 69.3421 32.8927 72.7456 34.9377L94.2531 47.8608C97.6566 49.9058 99.8179 53.3145 100.436 56.8442L102.958 75.4273Z")
        path.addPath(SVGPath.path("M96.2753 36.4355C99.1584 31.6371 105.598 30.0275 110.395 32.9099C115.193 35.7922 116.642 42.1426 113.759 46.941C110.875 51.7406 104.681 53.2857 99.8843 50.4033C95.0872 47.521 93.3913 41.2352 96.2753 36.4355Z"))
        let scale = door.width / 78.341
        return path.applying(CGAffineTransform(translationX: -69, y: -6).concatenating(CGAffineTransform(scaleX: scale, y: scale)))
    }()

    var body: some View {
        Canvas { context, _ in draw(context) }
            .frame(width: (Self.reach + Self.door.height * 1.3) * unit, height: Self.door.height * 2.4 * unit)
            .frame(width: Self.door.width * unit, height: Self.door.height * unit, alignment: .topLeading)
            .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext) {
        var context = context
        context.scaleBy(x: unit, y: unit)
        let bottom = Self.door.height
        let width = reveal * Self.reach
        let shown = Path(CGRect(x: -1, y: -bottom, width: width + 1, height: bottom * 2 + 1))
        // 影：ドアの下の辺を右下 45° へ伸ばし、上下を返した人の形を抜く。
        let mirror = CGAffineTransform(a: 1, b: 0, c: -1, d: -1, tx: bottom, ty: bottom * 2)
        let length = bottom * 1.3
        context.drawLayer { layer in
            let source = Path(CGRect(x: 0, y: bottom - length, width: min(width, Self.door.width), height: length))
            layer.fill(source.applying(mirror), with: .linearGradient(Gradient(colors: [Self.shade, Self.shade.opacity(0)]),
                startPoint: CGPoint(x: 0, y: bottom), endPoint: CGPoint(x: 0, y: bottom + bottom * 1.185)))
            guard person > 0, runner > -1.2 else { return }
            layer.blendMode = .destinationOut
            layer.opacity = person
            layer.concatenate(mirror)
            layer.clip(to: shown)
            if runner != 0 { layer.clip(to: Path(CGRect(origin: .zero, size: Self.door))) }
            layer.translateBy(x: runner * Self.door.width, y: 0)
            layer.fill(Self.figure, with: personShading(.black))
        }
        context.clip(to: shown)
        // 人がドアから出はじめたら、足の縁は消してドアの四角だけにする（動画）。
        // 足の縁は人と一緒に消える（起動の広がりの間も）。
        context.fill(Path(CGRect(origin: .zero, size: Self.door)), with: .color(Self.green))
        if runner == 0 && person > 0 {
            context.drawLayer { layer in
                layer.opacity = person
                layer.clip(to: { var p = Path(CGRect(x: -400, y: -400, width: 1200, height: 1200)); p.addRect(CGRect(origin: .zero, size: Self.door)); return p }(), style: FillStyle(eoFill: true))
                layer.fill(Self.outline, with: .color(Self.green))
            }
        }
        if entering > -0.7 {
            var comer = context
            comer.clip(to: Path(CGRect(origin: .zero, size: Self.door)))
            comer.translateBy(x: entering * Self.door.width, y: 0)
            comer.fill(Self.comer, with: .linearGradient(Gradient(colors: [.white.opacity(0), .white]),
                startPoint: CGPoint(x: -10.34, y: 0), endPoint: CGPoint(x: 17.12, y: 0)))
        }
        guard figure, person > 0, runner > -1.2 else { return }
        context.opacity = person
        if runner != 0 { context.clip(to: Path(CGRect(origin: .zero, size: Self.door))) }
        context.translateBy(x: runner * Self.door.width, y: 0)
        context.fill(Self.figure, with: personShading(.white))
    }
    private func personShading(_ color: Color) -> GraphicsContext.Shading {
        guard fadedPerson else { return .color(color) }
        return .linearGradient(Gradient(colors: [color.opacity(0), color]),
            startPoint: CGPoint(x: -0.185 * Self.door.width, y: 0), endPoint: CGPoint(x: 0.306 * Self.door.width, y: 0))
    }
}

// 起動の下の DreamCloud（オーナーの素材 DreamCloud Logo.svg、147×22）。色は動画のとおり灰 186。
struct DreamCloudMark: View {
    var body: some View {
        Image("dreamcloud-logo").resizable().renderingMode(.template).frame(width: 147, height: 22)
            .foregroundStyle(Color(white: 186 / 255)).accessibilityHidden(true)
    }
}

// 起動の演出（動画 0.79〜2.5 秒）。絵が左から現れ、待ち、ドアが画面いっぱいに広がって白へ消える。
// 広がるのは、次の画面が決まってから（ready）。
struct SplashLaunch: View {
    let ready: Bool
    let completed: () -> Void
    @State private var start: Date?
    @State private var exitAt: Date?
    @State private var held = false
    // task の中の ready は始めの値のまま。いまの値はここで持つ（ログイン済みだと、待ちの前に ready になる）。
    @State private var readyNow = false

    // 動画の時刻から、この演出の時刻へ（起動 0.79、広がり 1.62）。
    private static let reveal = Keyframes([(0, 0), (0.01, 0.025), (0.03, 0.045), (0.05, 0.075), (0.07, 0.16), (0.09, 0.2), (0.11, 0.26),
        (0.13, 0.32), (0.15, 0.39), (0.17, 0.54), (0.19, 0.62), (0.21, 0.7), (0.23, 0.77), (0.25, 0.835), (0.27, 0.89), (0.29, 1)])
    static let hold: Double = 0.83
    // 人はドアの左へ入っていき（ドアの縁で切れる）、薄くなって消える（動画 1.62〜2.0 秒をコマで測った）。
    private static let person = Keyframes([(0, 1), (0.05, 0.9), (0.1, 0.75), (0.2, 0.38), (0.27, 0.17), (0.33, 0.06), (0.38, 0)])
    // 人はドアと一緒には大きくならない。画面の上で左へずれ、頭のまわりで少しだけ大きくなり、広がるドアの左の縁で切れる。
    private static let shift = Keyframes([(0, 0), (0.05, -4), (0.1, -12), (0.15, -24), (0.2, -40), (0.27, -68), (0.33, -95), (0.4, -122)])
    private static let grow = Keyframes([(0, 1), (0.1, 1.03), (0.2, 1.08), (0.27, 1.12), (0.4, 1.17)])
    private static let zoom = Keyframes([(0, 0), (0.03, 0), (0.08, 0.011), (0.1, 0.034), (0.13, 0.068), (0.16, 0.157), (0.18, 0.212), (0.23, 0.405),
        (0.28, 0.647), (0.33, 0.9), (0.38, 1.144), (0.43, 1.38), (0.48, 1.575), (0.53, 1.72), (0.58, 1.87), (0.68, 2.2)])
    private static let fade = Keyframes([(0, 1), (0.26, 1), (0.28, 0.94), (0.38, 0.89), (0.48, 0.81), (0.58, 0.69), (0.68, 0.51), (0.78, 0.19), (0.86, 0)])
    private static let footer = Keyframes([(0, 0), (0.06, 0), (0.1, 8), (0.13, 19), (0.16, 40), (0.18, 60)])
    static let exitLength: Double = 0.88

    // 背の低い画面では、動画の寸法の画面を縮めて収める（VideoCanvas）。
    var body: some View { canvas.videoCanvas() }
    @ViewBuilder private var canvas: some View {
        TimelineView(.animation) { timeline in
            let time = start.map { CGFloat(timeline.date.timeIntervalSince($0)) } ?? 0
            let exit = exitAt.map { CGFloat(timeline.date.timeIntervalSince($0)) } ?? 0
            SplashFrame(reveal: Self.reveal(time), person: Self.person(exit), exiting: exitAt != nil, shift: Self.shift(exit), grow: Self.grow(exit), scale: exp(Self.zoom(exit)),
                        opacity: Self.fade(exit), footer: Self.footer(exit))
        }
        .overlay { if exitAt == nil { Color.clear.accessibilityIdentifier("launch.st.playing") } else { Color.clear.accessibilityIdentifier("launch.st.done") } }
        .accessibilityIdentifier("launch")
        .task {
            // 書体を先に読み、起動直後の引っかかりが過ぎてから始める（動画も白い間が 0.1 秒ある）。
            OnboardingFont.prepare()
            try? await Task.sleep(for: .milliseconds(150))
            start = .now
            try? await Task.sleep(for: .seconds(Self.hold))
            held = true
            if readyNow { begin() }
        }
        .onAppear { readyNow = ready }
        .onChange(of: ready) { _, next in
            readyNow = next
            if next && held { begin() }
        }
    }
    private func begin() {
        guard exitAt == nil else { return }
        exitAt = .now
        Task {
            try? await Task.sleep(for: .seconds(Self.exitLength))
            completed()
        }
    }
}

// 起動の1こま。402×874 でドアの左上が (153, 362)、幅 96.5（画面の真ん中）。
struct SplashFrame: View {
    var reveal: CGFloat = 1
    var person: Double = 1
    var exiting = false
    var shift: CGFloat = 0
    var grow: CGFloat = 1
    var scale: CGFloat = 1
    var opacity: Double = 1
    var footer: CGFloat = 0
    static let unit: CGFloat = 96.5 / ExitSign.door.width
    var body: some View {
        GeometryReader { geometry in
            let door = CGSize(width: ExitSign.door.width * Self.unit, height: ExitSign.door.height * Self.unit)
            let origin = CGPoint(x: (geometry.size.width - door.width) / 2, y: geometry.size.height / 2 - 3.3 - door.height / 2)
            ZStack(alignment: .topLeading) {
                Color.white
                // 広がり始めたら足の縁は消し（runner をわずかにずらす）、人は下の Canvas で描く。
                ExitSign(unit: Self.unit, reveal: reveal, person: person, runner: exiting ? -0.0001 : 0, figure: !exiting)
                    .scaleEffect(scale, anchor: UnitPoint(x: 0.5585, y: 0.512))
                    .offset(x: origin.x, y: origin.y)
                    .opacity(opacity)
                if exiting && person > 0 {
                    Canvas { context, _ in
                        let anchor = CGPoint(x: origin.x + 0.5585 * door.width, y: origin.y + 0.512 * door.height)
                        context.clip(to: Path(CGRect(x: anchor.x + (origin.x - anchor.x) * scale, y: anchor.y + (origin.y - anchor.y) * scale,
                                                     width: door.width * scale, height: door.height * scale)))
                        context.opacity = person
                        context.translateBy(x: origin.x + shift, y: origin.y)
                        context.scaleBy(x: Self.unit, y: Self.unit)
                        // 頭の中心（非常口.svg の 41.97, 19.18）のまわりで大きくなる。
                        context.translateBy(x: 18.41, y: 11.2)
                        context.scaleBy(x: grow, y: grow)
                        context.translateBy(x: -18.41, y: -11.2)
                        context.fill(ExitSign.figure, with: .color(.white))
                    }.opacity(opacity).allowsHitTesting(false)
                }
                DreamCloudMark().offset(y: footer)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).padding(.bottom, 24.3 * geometry.size.height / 874)
            }
        }.ignoresSafeArea().preferredColorScheme(.light).statusBarHidden()
    }
}

// オンボーディングの画面は、位置を動画の画面（402×874）で測った値で置いている。
// それより背の低い画面（iPhone SE の 375×667 など）では、高さが 874 になる広さで描いて、全体を縮めて収める
// （部品が重ならない。横は余った分だけ広くなる）。874 以上の画面では何もしない。
struct VideoCanvas: ViewModifier {
    static let height: CGFloat = 874
    func body(content: Content) -> some View {
        GeometryReader { geometry in
            let size = geometry.size
            let scale = min(1, size.height / Self.height)
            content
                .environment(\.videoCanvasScale, scale)
                .frame(width: size.width / scale, height: size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        }.ignoresSafeArea().ignoresSafeArea(.keyboard)
    }
}
extension EnvironmentValues {
    // 画面の点 ÷ この値 = 描く広さの点（キーボードの高さを直すのに使う）。
    @Entry var videoCanvasScale: CGFloat = 1
}
extension View {
    func videoCanvas() -> some View { modifier(VideoCanvas()) }
}
