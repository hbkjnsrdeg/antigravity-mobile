import SwiftUI

/// Compatibility wrapper for iOS 26+ `GlassEffectContainer` that passes content through unchanged on iOS 18.
struct GlassEffectContainerCompat<Content: View>: View {
    let spacing: CGFloat?
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            if let spacing {
                GlassEffectContainer(spacing: spacing) {
                    content()
                }
            } else {
                GlassEffectContainer {
                    content()
                }
            }
        } else {
            content()
        }
    }
}

extension View {
    /// Applies native Liquid Glass capsule styling on iOS 26+ and a frosted material capsule fallback on iOS 18.
    @ViewBuilder
    func mgyGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(
                    interactive ? .regular.tint(tint).interactive() : .regular.tint(tint),
                    in: .capsule
                )
            } else {
                self.glassEffect(
                    interactive ? .regular.interactive() : .regular,
                    in: .capsule
                )
            }
        } else {
            self
                .background {
                    ZStack {
                        Capsule().fill(.regularMaterial)
                        if let tint {
                            Capsule().fill(tint)
                        }
                    }
                }
                .overlay {
                    Capsule()
                        .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
                }
                .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 3)
        }
    }

    /// Applies `.glass` / `.glassProminent` button style on iOS 26+ and capsule `.bordered` / `.borderedProminent` on iOS 18.
    @ViewBuilder
    func mgyGlassButtonStyle(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
            } else {
                self.buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
        }
    }
}

// MARK: - iOS 17 compatibility shims (down-deploy 18.0 -> 17.0)
// iOS 18 才有 onGeometryChange / onScrollGeometryChange。这里包成 mgy* 版本：
//   iOS 18+ 走原生实现；iOS 17 上 onGeometryChange 用 GeometryReader 复刻，
//   onScrollGeometryChange 退化为不跟踪（自动贴底/回底按钮在 17 上不触发，其余不受影响）。

struct MgyScrollGeometry {
    var contentOffset: CGPoint = .zero
    var contentSize: CGSize = .zero
    var containerSize: CGSize = .zero
    var contentInsets: EdgeInsets = EdgeInsets()
}

private struct MgyGeometryObserver<Content: View, T: Equatable>: View {
    let transform: (GeometryProxy) -> T
    let action: (T, T) -> Void
    let content: () -> Content
    @State private var last: T?

    var body: some View {
        content()
            .background(
                GeometryReader { proxy in
                    Color.clear
                        .onAppear { last = transform(proxy) }
                        .onChange(of: transform(proxy)) { newValue in
                            let old = last ?? newValue
                            last = newValue
                            if old != newValue { action(old, newValue) }
                        }
                }
            )
    }
}

extension View {
    @ViewBuilder
    func mgyOnGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (GeometryProxy) -> T,
        action: @escaping (T, T) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            self.onGeometryChange(for: type, of: transform, action: action)
        } else {
            MgyGeometryObserver(transform: transform, action: action, content: { self })
        }
    }

    @ViewBuilder
    func mgyOnScrollGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (MgyScrollGeometry) -> T,
        action: @escaping (T, T) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollGeometryChange(for: T.self) { sg in
                transform(MgyScrollGeometry(contentOffset: sg.contentOffset,
                                            contentSize: sg.contentSize,
                                            containerSize: sg.containerSize,
                                            contentInsets: sg.contentInsets))
            } action: { old, new in
                action(old, new)
            }
        } else {
            self
        }
    }
}

// MARK: - iOS 17 compatibility shims · 第二块（1-arg 回调 / 滚动相位 / 初始锚点）

extension View {
    @ViewBuilder
    func mgyOnGeometryChange<T: Equatable>(
        for type: T.Type,
        of transform: @escaping (GeometryProxy) -> T,
        action: @escaping (T) -> Void
    ) -> some View {
        if #available(iOS 18.0, *) {
            self.onGeometryChange(for: type, of: transform) { newValue in action(newValue) }
        } else {
            MgyGeometryObserver(transform: transform, action: { _, newValue in action(newValue) }, content: { self })
        }
    }
}

/// iOS 17 上没有 ScrollPhase（iOS 18 类型），用同形枚举承接调用点
enum MgyScrollPhase {
    case idle, tracking, interacting, decelerating, animating
}

extension View {
    @ViewBuilder
    func mgyOnScrollPhaseChange(_ action: @escaping (MgyScrollPhase, MgyScrollPhase) -> Void) -> some View {
        if #available(iOS 18.0, *) {
            self.onScrollPhaseChange { oldPhase, newPhase in
                func map(_ p: ScrollPhase) -> MgyScrollPhase {
                    switch p {
                    case .idle: return .idle
                    case .tracking: return .tracking
                    case .interacting: return .interacting
                    case .decelerating: return .decelerating
                    case .animating: return .animating
                    @unknown default: return .idle
                    }
                }
                action(map(oldPhase), map(newPhase))
            }
        } else {
            self
        }
    }
}
