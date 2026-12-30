import SwiftUI
import UIKit

extension Color {
    static let carbs = Color("carbs")

    static let fresh = Color("fresh")

    static let glucose = Color("glucose")

    // The loopAccent color is intended to be use as the app accent color.
    public static let loopAccent = Color("accent")
}

// Color version of the UIColor context colors
public extension Color {
    static let agingColor = warning

    static let axisLabelColor = secondary

    static let axisLineColor = clear

    #if os(iOS)
        static let cellBackgroundColor = Color(UIColor.cellBackgroundColor)
        static let gridColor = Color(UIColor.gridColor)
        static let unknownColor = Color(UIColor.unknownColor)
    #endif

    static let carbTintColor = carbs

    static let critical = red

    static let destructive = critical

    static let glucoseTintColor = glucose

    static let invalid = critical

    static let insulinTintColor = insulin

    static let pumpStatusNormal = insulin

    static let staleColor = critical
}

extension Color {
    static let loopManualTemp = Color("ManualTempBasal")
    //   static let insulin = Color("Insulin")
    static let uam = Color("UAM")
    static let zt = Color("ZT")
    static let blueComplicationBackground = Color(red: 0.1176470588, green: 0.2352941176, blue: 0.3725490196)
    static let homeBackground = Color("HomeBackground")
    static let darkChartBackground = Color("DarkChartBackground")
}


// MARK: - BGTP appearance (display only)

enum BGTPPalette {
    static let background = Color(red: 0.025, green: 0.026, blue: 0.030)
    static let champagne = Color(red: 0.96, green: 0.88, blue: 0.69)
    static let gold = Color(red: 0.77, green: 0.59, blue: 0.29)
    static let silver = Color(red: 0.69, green: 0.71, blue: 0.73)

    private static func ramp(_ value: Double, _ stops: [(Double, Double, Double, Double)]) -> Color {
        guard value.isFinite, let first = stops.first, let last = stops.last else { return silver }
        let bounded = min(max(value, first.0), last.0)
        for (lower, upper) in zip(stops, stops.dropFirst()) where bounded <= upper.0 {
            let t = (bounded - lower.0) / (upper.0 - lower.0)
            return Color(
                red: (lower.1 + (upper.1 - lower.1) * t) / 255,
                green: (lower.2 + (upper.2 - lower.2) * t) / 255,
                blue: (lower.3 + (upper.3 - lower.3) * t) / 255
            )
        }
        return Color(red: last.1 / 255, green: last.2 / 255, blue: last.3 / 255)
    }

    // Visual gradient only. Alarm and statistics thresholds retain their own meaning.
    static func glucose(_ value: Double) -> Color {
        ramp(value, [
            (40, 255, 65, 56), (54, 255, 85, 48), (70, 255, 145, 35),
            (80, 225, 205, 35), (90, 155, 238, 45), (100, 0, 255, 0),
            (120, 44, 235, 100), (140, 28, 220, 160), (160, 28, 203, 212),
            (180, 40, 175, 250), (220, 66, 130, 255), (260, 88, 102, 246),
            (300, 125, 110, 255), (350, 120, 96, 240), (400, 112, 80, 232)
        ])
    }

    static func iob(_ value: Double) -> Color {
        ramp(value, [(-3, 244, 76, 80), (0, 198, 236, 250), (3, 94, 182, 249), (9.6, 82, 113, 224)])
    }

    static func tbr(_ value: Double) -> Color {
        ramp(value, [(0, 191, 239, 251), (1, 106, 192, 249), (2, 55, 144, 244), (3.5, 65, 94, 221)])
    }
}

struct BGTPBevel: Shape {
    var cut: CGFloat = 9

    func path(in rect: CGRect) -> Path {
        let c = min(cut, min(rect.width, rect.height) / 2)
        return Path { path in
            path.move(to: CGPoint(x: rect.minX + c, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - c, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + c))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
            path.addLine(to: CGPoint(x: rect.maxX - c, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + c, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - c))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + c))
            path.closeSubpath()
        }
    }
}

struct BGTPPlate: View {
    var strong = false

    var body: some View {
        let shape = BGTPBevel(cut: strong ? 12 : 8)
        shape
            .fill(
                LinearGradient(
                    colors: [Color(white: 0.19), Color(white: 0.065), Color(white: 0.12), Color(white: 0.030)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                )
            )
            .overlay {
                Canvas { context, size in
                    var lines = Path()
                    for y in stride(from: CGFloat(0), to: size.height, by: CGFloat(2)) {
                        lines.move(to: CGPoint(x: 0, y: y))
                        lines.addLine(to: CGPoint(x: size.width, y: y - 2))
                    }
                    context.stroke(lines, with: .color(.white.opacity(0.075)), lineWidth: 0.55)
                }
                .clipShape(shape)
            }
            .overlay {
                shape.fill(LinearGradient(
                    colors: [.clear, BGTPPalette.gold.opacity(0.08), .clear, Color.white.opacity(0.045), .clear],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            }
            .overlay {
                shape.stroke(
                    LinearGradient(
                        colors: [BGTPPalette.champagne, BGTPPalette.gold, Color(red: 0.39, green: 0.26, blue: 0.12), BGTPPalette.champagne],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    ),
                    lineWidth: strong ? 2.4 : 1.5
                )
            }
            .overlay {
                if strong {
                    BGTPBevel(cut: 9)
                        .stroke(BGTPPalette.champagne.opacity(0.52), lineWidth: 0.7)
                        .padding(3)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}


#if os(iOS)
struct BGTPScreenBackground: View {
    var body: some View {
        BGTPPalette.background
            .overlay {
                Canvas { context, size in
                    var grain = Path()
                    for y in stride(from: CGFloat(0), to: size.height, by: CGFloat(3)) {
                        grain.move(to: CGPoint(x: 0, y: y))
                        grain.addLine(to: CGPoint(x: size.width, y: y + 3))
                    }
                    context.stroke(grain, with: .color(.white.opacity(0.045)), lineWidth: 0.5)
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

struct BGTPForm<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let styledRows: Bool
    private let content: Content

    init(styledRows: Bool = true, @ViewBuilder content: () -> Content) {
        self.styledRows = styledRows
        self.content = content()
    }

    var body: some View {
        Form {
            if colorScheme == .dark && styledRows {
                content
                    .listRowBackground(BGTPPlate())
                    .listRowSeparatorTint(BGTPPalette.gold.opacity(0.30))
            } else {
                content
            }
        }
        .scrollContentBackground(colorScheme == .dark ? .hidden : .automatic)
        .bgtpScreenSurface()
    }
}

struct BGTPList<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        List {
            content
        }
        .scrollContentBackground(colorScheme == .dark ? .hidden : .automatic)
        .bgtpScreenSurface()
    }
}

private struct BGTPScreenSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.background {
            if colorScheme == .dark {
                BGTPScreenBackground()
            } else {
                Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            }
        }
    }
}

extension View {
    func bgtpScreenSurface() -> some View {
        modifier(BGTPScreenSurface())
    }
}
#endif
