import AppKit

/// Soft light along the whole edge of the notch, thickest in the middle. The swell stays where it
/// is: only its outline ripples, and the shades slide through it.
///
/// The light is worked out point by point in a small bitmap. That looks the same as blurred shapes
/// and takes a fraction of the work, which matters because it can run until you come back.
final class GlowView: NSView {
    /// Room around the black shape for the light.
    nonisolated static let margin: CGFloat = 48
    let shape: CGSize
    let tabs: Set<AppModel.Tab>
    private let light: Light
    private var timer: Timer?

    init(shape: CGSize, tabs: Set<AppModel.Tab>) {
        (self.shape, self.tabs) = (shape, tabs)
        light = Light(shape, tabs: tabs)
        super.init(frame: CGRect(x: 0, y: 0, width: light.width, height: light.height))
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        layer?.contentsGravity = .resize
        // With Reduce Motion the light stays still.
        layer?.contents = light.image(at: 5)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    override func viewDidMoveToWindow() {
        timer?.invalidate()
        timer = nil
        guard window != nil, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        // 20 frames a second: the light is slow and soft, so more would only cost power.
        let timer = Timer(timeInterval: 1 / 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
        timer.tolerance = 0.01
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        step()
    }

    private func step() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = light.image(at: ProcessInfo.processInfo.systemUptime)
        CATransaction.commit()
    }
}

/// The light around a black shape whose top edge is the edge of the screen. One pixel per point.
struct Light {
    private struct Spot {
        var pixel: Int
        /// The column of the shape it is in, and the point of the edge next to it.
        var x: Int
        var along: Int
        /// How far out from the edge.
        var out: Double
    }

    let width: Int, height: Int
    private let length: Double
    /// The width of the black shape.
    private let across: Int
    private let spots: [Spot]
    private let tabs: Set<AppModel.Tab>
    private struct Layer {
        /// How much of the light's height it fills.
        var reach: Double
        var blur: Double
        /// The shades it moves between, for Reviews and for Mine.
        var reviews, mine: (from: SIMD3<Double>, to: SIMD3<Double>)
        /// The strengths it moves between.
        var low, high: Double

        init(reach: Double, blur: Double, reviews: (Int, Int), mine: (Int, Int), low: Double, high: Double) {
            func color(_ hex: Int) -> SIMD3<Double> {
                SIMD3(Double(hex >> 16 & 255), Double(hex >> 8 & 255), Double(hex & 255)) / 255
            }
            (self.reach, self.blur, self.low, self.high) = (reach, blur, low, high)
            (self.reviews, self.mine) = ((color(reviews.0), color(reviews.1)), (color(mine.0), color(mine.1)))
        }
    }

    /// From the outside in: deep orange or teal to nearly white.
    private static let layers = [
        Layer(reach: 1, blur: 3, reviews: (0xd64e12, 0xf07e3a), mine: (0x007684, 0x00a0b0), low: 0.6, high: 0.76),
        Layer(reach: 0.7, blur: 1.8, reviews: (0xe05c1e, 0xffa054), mine: (0x008c9a, 0x00bece), low: 0.6, high: 0.9),
        Layer(reach: 0.42, blur: 1.2, reviews: (0xf4863e, 0xffce98), mine: (0x00b4c5, 0x8ce6ee), low: 0.55, high: 0.95),
        Layer(reach: 0.17, blur: 0.7, reviews: (0xffd6aa, 0xfff7ee), mine: (0xaaeef4, 0xeefdff), low: 0.08, high: 0.85),
    ]

    /// How thick the light is at a point of the edge: 2 at the ends, 10 in the middle. It never changes.
    private static func swell(_ s: Double, of length: Double) -> Double {
        2 + 8 * pow(sin(.pi * min(max(s / length, 0), 1)), 2.4)
    }

    /// Small, uneven ripples that run along the outline, between -1 and 1.
    private static func ripple(_ s: Double, _ t: Double, _ k: Double) -> Double {
        0.46 * sin(s / 11 - 0.95 * t + k) + 0.32 * sin(s / 7.3 + 0.7 * t + 2.1 * k + 1.2 * sin(0.23 * t)) + 0.22
            * sin(s / 17 - 0.5 * t + 4 * k)
    }

    /// Which shade sits where, between 0 and 1. It slides along the edge at its own pace.
    private static func shade(_ x: Double, _ t: Double, _ k: Double) -> Double {
        let v = 0.5 + 0.5 * (0.6 * sin(x / 27 - 0.62 * t + k) + 0.4 * sin(x / 15 + 0.41 * t + 2.3 * k))
        return v * v * (3 - 2 * v)
    }

    /// How much of the light at `x`, from 0 on the left to 1 on the right, is for Mine. With news on both tabs one color goes over into the other in the middle, in the order of the tabs.
    private func share(_ x: Double) -> Double {
        guard tabs.contains(.mine) else { return 0 }
        guard tabs.contains(.reviews) else { return 1 }
        let v = min(max((x - 0.38) / 0.24, 0), 1)
        return v * v * (3 - 2 * v)
    }

    init(_ shape: CGSize, tabs: Set<AppModel.Tab>, radius r: Double = 10) {
        let m = Double(GlowView.margin)
        let w = shape.width
        let h = shape.height
        let side = h - r
        let corner = Double.pi * r / 2
        let all = 2 * side + 2 * corner + w - 2 * r
        let width = Int(w + 2 * m)
        let height = Int(h + m)
        var spots: [Spot] = []
        for row in 0..<height {
            for column in 0..<width {
                let x = Double(column) + 0.5 - m
                let y = Double(row) + 0.5
                // The shape is symmetric: measure from the nearer side.
                let isLeft = x < w / 2
                let inward = isLeft ? x : w - x
                var along: Double
                var out: Double
                if y <= side {
                    (along, out) = (y, -inward)
                } else if inward >= r {
                    (along, out) = (side + corner + inward - r, y - h)
                } else {
                    let dx = r - inward
                    let dy = y - side
                    (along, out) = (side + r * atan2(dy, dx), (dx * dx + dy * dy).squareRoot() - r)
                }
                if !isLeft { along = all - along }
                // The shape covers what is further in.
                if out > -4, out < 22 {
                    spots.append(
                        Spot(
                            pixel: row * width + column, x: min(max(Int(x), 0), Int(w)),
                            along: Int(min(max(along, 0), all) * 2), out: out))
                }
            }
        }
        (self.width, self.height, length, across, self.spots, self.tabs) = (width, height, all, Int(w), spots, tabs)
    }

    func image(at t: Double) -> CGImage? {
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        // The outline and the shades change along the edge only, so work them out once for each point of it.
        let lines = Light.layers.enumerated().map { k, layer in
            (0...Int(length * 2)).map { i in
                let s = Double(i) / 2
                let thick = Light.swell(s, of: length)
                return layer.reach * thick + (0.35 + 0.06 * thick) * (1 - 0.22 * Double(k))
                    * Light.ripple(s, t, Double(k) * 0.5)
            }
        }
        let colors = Light.layers.enumerated().map { k, layer in
            (0...across).map { x -> (color: SIMD3<Double>, opacity: Double) in
                let e = Light.shade(Double(x), t, Double(k) * 0.9)
                // The nearly white one fades toward the ends.
                let middle = k == Light.layers.count - 1 ? 0.35 + 0.65 * sin(.pi * Double(x) / Double(across)) : 1
                let share = share(Double(x) / Double(across))
                let from = layer.reviews.from + (layer.mine.from - layer.reviews.from) * share
                let to = layer.reviews.to + (layer.mine.to - layer.reviews.to) * share
                return (from + (to - from) * e, (layer.low + (layer.high - layer.low) * e) * middle)
            }
        }
        for spot in spots {
            var color = SIMD3<Double>.zero
            var alpha = 0.0
            for (k, layer) in Light.layers.enumerated() {
                let top = (lines[k][spot.along] - spot.out) / layer.blur
                guard top > -3 else { continue }
                let shade = colors[k][spot.x]
                // Between the outline and 4 points inside the edge.
                let a = shade.opacity * (Light.soft(top) - Light.soft(-(spot.out + 4) / layer.blur))
                color = color * (1 - a) + shade.color * a
                alpha = alpha * (1 - a) + a
            }
            guard alpha > 0 else { continue }
            let at = spot.pixel * 4
            for c in 0..<3 { pixels[at + c] = UInt8(color[c] * 255) }
            pixels[at + 3] = UInt8(alpha * 255)
        }
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB)
        else { return nil }
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data,
            decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// How much light a blurred edge lets through, `z` blurs inside of it.
    private static func soft(_ z: Double) -> Double {
        z <= -4 ? 0 : z >= 4 ? 1 : table[Int((z + 4) * 64)]
    }

    private static let table = (0..<512).map { 1 / (1 + exp(-1.702 * ((Double($0) + 0.5) / 64 - 4))) }
}
