import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject var session: ClientSession

    var body: some View {
        if session.isConnected {
            TrackpadScreen()
        } else {
            DiscoveryScreen()
        }
    }
}

struct DiscoveryScreen: View {
    @EnvironmentObject var session: ClientSession
    @AppStorage("manualIP") private var manualIP = "192.168.0.100"

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black, .indigo.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Image(systemName: "rectangle.and.hand.point.up.left.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.white)
                    .padding(.top, 64)

                Text("Trackphone")
                    .font(.largeTitle).bold()
                    .foregroundStyle(.white)

                Text(session.status)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)

                List {
                    Section {
                        ForEach(session.discovered) { host in
                            Button {
                                session.connect(to: host)
                            } label: {
                                HStack {
                                    Image(systemName: "desktopcomputer")
                                    VStack(alignment: .leading) {
                                        Text(host.name).bold()
                                        Text("Tap to connect")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                    } header: {
                        Text("Available Macs")
                    } footer: {
                        Text("Both devices must be on the same Wi-Fi network.")
                    }
                }
                .scrollContentBackground(.hidden)
                .background(.clear)

                HStack {
                    TextField("Mac IP", text: $manualIP)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.decimalPad)
                        .autocorrectionDisabled()
                    Button("Connect") { session.connectManually(ip: manualIP.trimmingCharacters(in: .whitespaces)) }
                        .buttonStyle(.borderedProminent)
                }
                .padding(.horizontal)
            }
        }
    }
}

struct TrackpadScreen: View {
    @EnvironmentObject var session: ClientSession

    var body: some View {
        ZStack(alignment: .top) {
            Color(white: 0.06).ignoresSafeArea()

            TrackpadRepresentable { surface, touches in
                session.sendTouches(surface: surface, touches: touches)
            }
            .ignoresSafeArea()
            .overlay(
                GeometryReader { geo in
                    TouchRippleOverlay(touches: session.liveTouches, size: geo.size)
                }
                .allowsHitTesting(false)
            )

            HStack {
                Button {
                    session.disconnect()
                } label: {
                    Label("Disconnect", systemImage: "xmark.circle.fill")
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .foregroundStyle(.white)

                MiniTrackpadIndicator(touches: session.liveTouches)

                Spacer()
                if let host = session.connectedHost {
                    HStack(spacing: 6) {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text(host.name)
                            .font(.caption).bold()
                    }
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .foregroundStyle(.white)
                }
            }
            .padding()
        }
        .defersSystemGestures(on: .bottom)
        .persistentSystemOverlays(.hidden)
    }
}

private func touchColor(forCount count: Int) -> Color {
    switch count {
    case 1: return .white
    case 2: return .orange
    case 3: return .green
    default: return .purple
    }
}

/// Mini trackpad indicator, styled after the macOS Trackpad settings preview.
private struct MiniTrackpadIndicator: View {
    let touches: [TouchSample]
    private let size = CGSize(width: 64, height: 48) // 4:3

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(.ultraThinMaterial)
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(.white.opacity(0.6), lineWidth: 1)
            ForEach(touches, id: \.id) { t in
                Circle()
                    .fill(touchColor(forCount: touches.count))
                    .frame(width: 8, height: 8)
                    .position(x: CGFloat(t.x) * size.width, y: CGFloat(t.y) * size.height)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// Touch ripple: a soft circle under each contact that expands and fades on lift.
/// Must be layered with .allowsHitTesting(false) so it never swallows a touch.
private struct TouchRippleOverlay: View {
    let touches: [TouchSample]
    let size: CGSize

    @State private var lastKnown: [UInt32: TouchSample] = [:]
    @State private var ripples: [Ripple] = []

    private struct Ripple: Identifiable {
        let id = UUID()
        let point: CGPoint
        let color: Color
    }

    var body: some View {
        ZStack {
            ForEach(touches, id: \.id) { t in
                Circle()
                    .fill(touchColor(forCount: touches.count))
                    .frame(width: 44, height: 44)
                    .opacity(0.3)
                    .position(x: CGFloat(t.x) * size.width, y: CGFloat(t.y) * size.height)
            }
            ForEach(ripples) { r in
                RippleBurst(point: r.point, color: r.color) {
                    ripples.removeAll { $0.id == r.id }
                }
            }
        }
        .onChange(of: touches) { _ in
            let currentIDs = Set(touches.map(\.id))
            for (id, sample) in lastKnown where !currentIDs.contains(id) {
                ripples.append(Ripple(
                    point: CGPoint(x: CGFloat(sample.x) * size.width, y: CGFloat(sample.y) * size.height),
                    color: touchColor(forCount: lastKnown.count)
                ))
            }
            lastKnown = Dictionary(uniqueKeysWithValues: touches.map { ($0.id, $0) })
        }
    }
}

private struct RippleBurst: View {
    let point: CGPoint
    let color: Color
    let onDone: () -> Void

    @State private var scale: CGFloat = 1
    @State private var opacity: Double = 0.35

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 44, height: 44)
            .scaleEffect(scale)
            .opacity(opacity)
            .position(point)
            .onAppear {
                withAnimation(.easeOut(duration: 0.3)) {
                    scale = 1.8
                    opacity = 0
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: onDone)
            }
    }
}
