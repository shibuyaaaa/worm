import SwiftUI

/// One source-sized plate from the forest artwork. Keeping every plate on the
/// same canvas makes the animated masks line up exactly with the final scene.
struct ForestHomeScene: View {
    enum Layer {
        case atmosphere
        case trees
        case ground
        case foreground

        var assetName: String {
            switch self {
            case .atmosphere: "ForestHomeBackground"
            case .trees: "ForestHomeTrees"
            case .ground: "ForestHomeGround"
            case .foreground: "ForestHomeForeground"
            }
        }
    }

    let layer: Layer

    var body: some View {
        Image(layer.assetName)
            .resizable(resizingMode: .stretch)
            .interpolation(.high)
            .antialiased(true)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

/// Drops the habitat into the room: the sky fades up while the ground and the
/// two trees fall into place nearly together, overshooting a touch when the
/// build is driven by a bouncy spring. Every plate keeps its final geometry;
/// only its offset moves.
struct ForestHomeBackdrop: View {
    let buildProgress: CGFloat

    var body: some View {
        let atmosphere = forestPhase(buildProgress, from: 0, to: 0.4)
        let ground = forestDrop(buildProgress, from: 0.0, to: 0.7)
        let leftTree = forestDrop(buildProgress, from: 0.08, to: 0.8)
        let rightTree = forestDrop(buildProgress, from: 0.14, to: 0.86)

        ZStack {
            ForestHomeScene(layer: .atmosphere)
                .opacity(atmosphere)

            ForestHomeScene(layer: .trees)
                .mask(ForestTreeSideMask(side: .left))
                .offset(y: -90 * (1 - leftTree))
                .opacity(min(1, leftTree * 3))

            ForestHomeScene(layer: .trees)
                .mask(ForestTreeSideMask(side: .right))
                .offset(y: -90 * (1 - rightTree))
                .opacity(min(1, rightTree * 3))

            ForestHomeScene(layer: .ground)
                .offset(y: -50 * (1 - ground))
                .opacity(min(1, ground * 3))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Near detail drops in last, just behind the trees.
struct ForestHomeForeground: View {
    let buildProgress: CGFloat

    var body: some View {
        let foreground = forestDrop(buildProgress, from: 0.2, to: 1)
        ForestHomeScene(layer: .foreground)
            .offset(y: -70 * (1 - foreground))
            .opacity(min(1, foreground * 3))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private enum ForestSide {
    case left
    case right
}

private struct ForestTreeSideMask: Shape {
    let side: ForestSide

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addRect(CGRect(
            x: side == .left ? 0 : rect.width * 0.49,
            y: 0,
            width: rect.width * 0.51,
            height: rect.height
        ))
        return path
    }
}

/// Like `forestPhase`, but past the end it keeps going instead of stopping at
/// 1, so a spring's overshoot reads as the plate landing and settling.
private func forestDrop(_ value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
    let x = max((value - start) / (end - start), 0)
    return x < 1 ? x * x * (3 - 2 * x) : x
}

private func forestPhase(_ value: CGFloat, from start: CGFloat, to end: CGFloat) -> CGFloat {
    let x = min(max((value - start) / (end - start), 0), 1)
    return x * x * (3 - 2 * x)
}
