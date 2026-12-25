import SwiftUI

struct CameraScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var listOpen = false
    @Environment(\.layoutDirection) private var reading
    @State private var choosingTimer = false
    @State private var dragStart: CGSize?
    @State private var pinchStart: CGFloat?
    /// The line about moving the outline has been up long enough. It returns at the next start, until the first photo.
    @State private var hintOver = false
    #if DEBUG
    @State private var tipsOpen = UserDefaults.standard.string(forKey: "screen") == "tips"
    #else
    @State private var tipsOpen = false
    #endif

    var body: some View {
        @Bindable var model = model
        GeometryReader { geo in
            // The picture keeps the camera's own 3:4 shape, so what you line up is what you get.
            let controls: CGFloat = geo.size.height < 700 ? 156 : 226
            let height = min(geo.size.width * 4 / 3, geo.size.height - controls)
            VStack(spacing: 0) {
                viewfinder
                    .frame(width: height * 3 / 4, height: height)
                    .clipped()
                    .overlay(alignment: .top) { corners }
                    // The camera picture, the outline and the finger that moves it are not mirrored in Arabic. Neither are the controls on them.
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity)
                    .background(Color.navy)
                panel(compact: controls < 200)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.vermilion.ignoresSafeArea(edges: [.bottom, .horizontal]))
            }
        }
        .belowWindowButtons()
        .background(Color.navy.ignoresSafeArea())
        .statusBarHidden(false)
        .steadyText()
        .preferredColorScheme(.dark)
        .task {
            await model.camera.start()
            await model.finishWaitingPhoto()
        }
        .onChange(of: phase) { _, now in
            if now == .active { Task { await model.camera.start() } } else if now == .background {
                model.stopCountdown()
                model.camera.stop()
            }
        }
        .onChange(of: model.camera.pause) { _, now in if now != nil { model.stopCountdown() } }
        .fullScreenCover(isPresented: $listOpen) { PoseListView() }
        .fullScreenCover(item: $model.shot) { ResultView(shot: $0) }
    }

    private var hint: String? {
        if tipsOpen { return nil }
        if model.swapHint { return String(localized: "Hand over the phone, then stand in the outline") }
        return model.hintDone || hintOver ? nil : String(localized: "Drag or pinch the outline")
    }

    private var viewfinder: some View {
        GeometryReader { geo in
            ZStack {
                #if targetEnvironment(simulator)
                SampleScene(pose: model.pose, placement: model.placement)
                #else
                CameraPreview(engine: model.camera.engine)
                #endif
                OutlineView(pose: model.pose, placement: model.placement, color: model.lineColor, thick: model.thickLine)
                if let pause = model.camera.pause {
                    Color.navy.opacity(0.85)
                    Text(pause.message.local).font(.strong(20)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).padding(.horizontal, 32)
                } else if let left = model.countdown {
                    Text("\(left)").font(.title(150)).foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 10)
                        .contentTransition(.numericText(countsDown: true))
                } else if let hint {
                    VStack {
                        Spacer()
                        Text(hint).font(.strong(16)).foregroundStyle(Color.navy)
                            .padding(.horizontal, 16).padding(.vertical, 12).background(.white)
                    }.padding(.bottom, 14)
                    // It covers the feet, so it goes away by itself. Handing over the phone takes a little longer.
                    .task(id: model.swapHint) {
                        let swap = model.swapHint
                        try? await Task.sleep(for: .seconds(swap ? 12 : 6))
                        guard !Task.isCancelled else { return }
                        withAnimation(.easeOut(duration: 0.2)) { if swap { model.swapHint = false }; hintOver = true }
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(drag(in: geo.size).simultaneously(with: pinch))
            .onTapGesture(count: 2) { withAnimation(.easeOut(duration: 0.2)) { model.placement = Placement(flipped: model.placement.flipped) } }
            .accessibilityElement()
            .accessibilityLabel(model.camera.pause?.message.local ?? String(localized: "Camera with the outline: \(model.pose.title.local)"))
            .accessibilityValue(hint ?? "")
            .accessibilityAdjustableAction { direction in
                model.placement.setScale(model.placement.scale * (direction == .increment ? 1.1 : 0.9))
            }
        }
    }

    /// Tips on the left, flash and lens on the right. Both sit above the outline's head.
    private var corners: some View {
        HStack(alignment: .top) {
            if model.pose.tips != nil {
                Button { withAnimation(.easeOut(duration: 0.15)) { tipsOpen.toggle() } } label: {
                    if tipsOpen, let tips = model.pose.tips, let group = model.pose.group {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("For them").font(.strong(15))
                            Text(tips.map(\.text.local).joined(separator: " ")).font(.plain(15))
                            Text("For you").font(.strong(15)).padding(.top, 6)
                            Text(group.photographer.local).font(.plain(15))
                        }
                        .multilineTextAlignment(.leading)
                        .environment(\.layoutDirection, reading)
                        .padding(12)
                        .frame(maxWidth: 270, alignment: .leading)
                    } else {
                        Image(systemName: "lightbulb").font(.system(size: 20, weight: .semibold)).frame(width: 44, height: 44)
                    }
                }
                .buttonStyle(.plain)
                .background(.white)
                .accessibilityLabel(tipsOpen ? tipsRead : String(localized: "How to pose"))
            }
            Spacer()
            if !tipsOpen {
                IconButton(icon: model.camera.flash ? "bolt.fill" : "bolt.slash", label: model.camera.flash ? "Flash, on" : "Flash, off", fill: .white) {
                    model.camera.toggleFlash()
                }
            }
            if !tipsOpen, model.camera.zooms.count > 1 {
                Button { model.camera.nextZoom() } label: {
                    Text(verbatim: zoomName).font(.strong(15)).frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .background(.white)
                .accessibilityLabel("Zoom, \(zoomName)")
            }
        }
        .foregroundStyle(Color.navy)
        .padding(10)
        .onChange(of: model.pose) { tipsOpen = false }
    }

    private var zoomName: String { model.camera.zoom.formatted() + "×" }
    private var tipsRead: String {
        ((model.pose.tips ?? []).map(\.text.local) + [model.pose.group?.photographer.local ?? ""]).joined(separator: " ")
    }

    private func drag(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let start = dragStart ?? model.placement.offset
                dragStart = start
                model.placement.offset = OutlineLayout.clamp(
                    CGSize(width: start.width + value.translation.width, height: start.height + value.translation.height), in: size)
            }
            .onEnded { _ in dragStart = nil; model.hintDone = true; model.swapHint = false }
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? model.placement.scale
                pinchStart = start
                model.placement.setScale(start * value.magnification)
            }
            .onEnded { _ in pinchStart = nil; model.hintDone = true; model.swapHint = false }
    }

    private func panel(compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 14) {
            HStack(spacing: 2) {
                if choosingTimer {
                    timerChoice
                } else {
                    Headline(model.pose.title, compact ? 22 : 26).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                    Spacer(minLength: 4)
                    Button { withAnimation(.easeOut(duration: 0.15)) { choosingTimer = true } } label: {
                        // A chosen time takes the place of the word.
                        tool("timer", model.timer > 0 ? "\(model.timer) s" : "Timer")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.timer > 0 ? "Timer, \(model.timer) seconds" : "Timer, off")
                    Button { model.placement.flipped.toggle() } label: {
                        tool("arrow.left.and.right.righttriangle.left.righttriangle.right", "Mirror")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Flip the outline")
                    .accessibilityInputLabels([Text("Mirror"), Text("Flip the outline")])
                    Button { Task { await model.camera.swap() } } label: {
                        tool("arrow.triangle.2.circlepath.camera", "Switch")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(model.camera.front ? "Use the back camera" : "Use the front camera")
                    .accessibilityInputLabels([Text("Switch"), Text(model.camera.front ? "Use the back camera" : "Use the front camera")])
                }
            }
            .frame(height: 44)
            if !compact { poseRow }
            HStack {
                Button { listOpen = true } label: { Text("All poses").lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 60, maxHeight: 60, alignment: .leading).contentShape(Rectangle()) }
                shutter
                Button { model.nextPose() } label: { Text("Next pose").lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.trailing).frame(maxWidth: .infinity, minHeight: 60, maxHeight: 60, alignment: .trailing).contentShape(Rectangle()) }
            }
            .font(.strong(17))
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color.navy)
        .padding(.horizontal, 20)
        .padding(.top, 6)
    }

    /// A small picture with its name under it, because the pictures alone are easy to mix up.
    private func tool(_ icon: String, _ word: LocalizedStringKey) -> some View {
        VStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).frame(height: 24)
            Text(word).font(.strong(12)).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(width: 56).frame(minHeight: 44).contentShape(Rectangle())
    }

    private var timerChoice: some View {
        HStack(spacing: 8) {
            ForEach([0, 3, 10], id: \.self) { seconds in
                Button {
                    model.timer = seconds
                    withAnimation(.easeOut(duration: 0.15)) { choosingTimer = false }
                } label: {
                    Text(seconds == 0 ? "No timer" : "\(seconds) seconds")
                        .font(.strong(16))
                        .foregroundStyle(model.timer == seconds ? Color.white : Color.navy)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(model.timer == seconds ? Color.navy : Color.white)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(model.timer == seconds ? .isSelected : [])
            }
        }
    }

    private var poseRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 6) {
                    ForEach(Array(model.row.enumerated()), id: \.element.id) { i, pose in
                        Button { model.select(pose) } label: {
                            Figure(pose: pose, outfit: .at(i % 6))
                                .padding(5)
                                .frame(width: 52, height: 58)
                                .background(Outfit.at(i % 6).card)
                                .overlay { if pose == model.pose { Rectangle().strokeBorder(Color.navy, lineWidth: 4) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(pose.title.local)
                        .accessibilityAddTraits(pose == model.pose ? .isSelected : [])
                        .id(pose.id)
                    }
                }.padding(.horizontal, 20)
            }
            .frame(height: 58)
            .padding(.horizontal, -20)
            .onAppear { proxy.scrollTo(model.pose.id, anchor: .center) }
            // The purchase is confirmed a moment after opening, and only then do the paid poses join the row.
            .onChange(of: model.row.count) { proxy.scrollTo(model.pose.id, anchor: .center) }
            .onChange(of: model.pose) { _, now in withAnimation(.easeOut(duration: 0.2)) { proxy.scrollTo(now.id, anchor: .center) } }
        }
    }

    private var shutter: some View {
        Button { Task { await model.press() } } label: {
            ZStack {
                Circle().fill(Color.navy)
                Circle().fill(Color.vermilion).padding(5)
                if model.countdown != nil {
                    RoundedRectangle(cornerRadius: 4).fill(.white).frame(width: 28, height: 28)
                } else {
                    Circle().fill(.white).padding(8).opacity(model.capturing ? 0.5 : 1)
                }
            }.frame(width: 76, height: 76)
        }
        .buttonStyle(.plain)
        .disabled(model.camera.pause != nil)
        .opacity(model.camera.pause == nil ? 1 : 0.4)
        .sensoryFeedback(.impact, trigger: model.capturing) { _, now in now }
        .accessibilityLabel(model.countdown == nil ? "Take photo" : "Stop the timer")
    }
}
