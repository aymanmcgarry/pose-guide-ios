import PhotosUI
import SwiftUI

struct PoseListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    enum Tab: Hashable { case all, hearts, new, group(PoseGroup) }
    @State private var tab: Tab
    @State private var tapped: Pose?
    @State private var paywall = false
    @State private var settings = false
    @State private var justPaid: Bool
    @State private var picking = false
    @State private var picked: PhotosPickerItem?
    /// Looking for the person in the photo. A photo that still has to come from iCloud can take long, so it can be stopped.
    @State private var making: Task<Void, Never>?
    @State private var made: MadeOutline?
    @State private var problem: String?

    init(justPaid: Bool = false, tapped: Pose? = nil, tab: Tab = .all) {
        _tab = State(initialValue: tab)
        _justPaid = State(initialValue: justPaid)
        _tapped = State(initialValue: tapped)
    }

    struct MadeOutline: Identifiable { let id = UUID(); let result: OutlineMaker.Result }

    var body: some View {
        VStack(spacing: 0) {
            header
            if justPaid { openBanner }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if tab == .new { newPoses } else {
                            if tab == .all, !model.own.isEmpty { ownRows }
                            ForEach(rows, id: \.first!.pose.id) { row in rowView(row) }
                        }
                    }
                }
                .onChange(of: justPaid) { _, now in
                    guard now, let tapped, let row = rows.first(where: { $0.contains { $0.pose == tapped } }) else { return }
                    withAnimation { proxy.scrollTo(row.first!.pose.id, anchor: .center) }
                }
                .onChange(of: tab) { if let first = rows.first?.first { proxy.scrollTo(first.pose.id, anchor: .top) } }
            }
        }
        .belowWindowButtons()
        .background(Color.navy.ignoresSafeArea())
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .steadyText()
        .overlay { if making != nil { working } }
        .onChange(of: model.hearts) { if tab == .hearts, model.heartPoses.isEmpty { tab = .all } }
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in if let item { make(item) } }
        .fullScreenCover(isPresented: $paywall) { PaywallView { justPaid = true } }
        .fullScreenCover(item: $made) { item in
            OwnOutlineView(result: item.result) { again in
                made = nil
                if again { startPicking() } else { dismiss() }
            }
        }
        .sheet(isPresented: $settings) { SettingsView() }
        .tells($problem)
    }

    private func titleRow(_ size: CGFloat, icon: Bool = true, words: Bool = true) -> some View {
        HStack(spacing: 8) {
            if words { Headline("Poses", size).fixedSize() } else { Headline("Poses", size).lineLimit(1).minimumScaleFactor(0.6) }
            Spacer(minLength: 0)
            Button(action: startPicking) {
                HStack(spacing: 6) {
                    if icon { Image(systemName: "photo") }
                    if words { Text("My photo").lineLimit(1).fixedSize() }
                }
                .font(.strong(16)).foregroundStyle(Color.navy)
                .padding(.horizontal, 12).frame(height: 44).background(.white)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Copy a pose from my photo")
            IconButton(icon: "gearshape", label: "Settings", fill: .navyLight, ink: .white) { settings = true }
            IconButton(icon: "xmark", label: "Close", fill: .navyLight, ink: .white) { dismiss() }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            // A small iPhone gets a smaller title and a photo button with words only. With large text only its picture is left, so nothing is cut off.
            ViewThatFits(in: .horizontal) {
                titleRow(32)
                titleRow(27, icon: false)
                titleRow(32, words: false)
            }
            // Smaller letters when the words would touch.
            ViewThatFits(in: .horizontal) {
                tabs(17)
                tabs(15)
                tabs(13)
            }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 4)
    }

    private func tabs(_ size: CGFloat) -> some View {
        HStack(spacing: 0) {
            tabButton("All", .all, size)
            if !model.heartPoses.isEmpty {
                Spacer(minLength: 8)
                Button { tab = .hearts } label: {
                    Image(systemName: tab == .hearts ? "heart.fill" : "heart").font(.system(size: 19, weight: .semibold))
                        .frame(minWidth: 36, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hearts")
                .accessibilityAddTraits(tab == .hearts ? .isSelected : [])
            }
            // Built in from the first update on, when next-month.py turns it on. Version 1 has no list to show.
            #if DEBUG || ADDED_POSES
            if !model.catalog.sets.isEmpty {
                Spacer(minLength: 8)
                tabButton("New", .new, size, spoken: "New each month")
            }
            #endif
            ForEach(PoseGroup.allCases) { g in
                Spacer(minLength: 8)
                tabButton(g.title, .group(g), size)
            }
        }
    }

    private func tabButton(_ title: String, _ value: Tab, _ size: CGFloat, spoken: String? = nil) -> some View {
        Button { tab = value } label: {
            Text(title.local).font(tab == value ? .strong(size) : .plain(size)).opacity(tab == value ? 1 : 0.78)
                .lineLimit(1).fixedSize()
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel((spoken ?? (value == .group(.two) ? "Two people" : title)).local)
        .accessibilityAddTraits(tab == value ? .isSelected : [])
    }

    private var rows: [[PoseCard]] {
        switch tab {
        case .all: PoseCard.rows(of: model.poses)
        case .hearts: PoseCard.rows(of: model.heartPoses)
        case .new: model.catalog.sets.reversed().flatMap { PoseCard.rows(of: $0.poses) }
        case .group(let group): PoseCard.rows(of: model.poses.filter { $0.group == group })
        }
    }

    @ViewBuilder private func rowView(_ row: [PoseCard]) -> some View {
        if row.count == 1, let item = row.first {
            card(item, wide: true)
        } else {
            HStack(spacing: 0) { ForEach(row, id: \.pose.id) { card($0, wide: false) } }
        }
    }

    private func card(_ item: PoseCard, wide: Bool) -> some View {
        let look = Outfit.at(item.index), open = model.access.canUse(item.pose), standing = item.pose.h > 1000
        let left = item.index % 2 == 1
        return Button { choose(item.pose) } label: {
            look.card
                .overlay(alignment: standing ? .top : .bottom) {
                    if wide {
                        Figure(pose: item.pose, outfit: look)
                            .frame(width: 180, height: standing ? 320 : 180)
                            .frame(maxWidth: .infinity, alignment: left ? .leading : .trailing)
                            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, standing ? 0 : 14)
                    } else {
                        Figure(pose: item.pose, outfit: look)
                            .frame(height: standing ? 260 : 144)
                            .padding(.horizontal, 14).padding(.top, 46).padding(.bottom, standing ? 0 : 14)
                    }
                }
                .overlay(alignment: wide ? (left ? .bottomTrailing : .bottomLeading) : .topLeading) {
                    if wide {
                        Headline(item.pose.title, 32).multilineTextAlignment(left ? .trailing : .leading)
                            .frame(width: 180, alignment: left ? .trailing : .leading).padding(18)
                    } else {
                        Text(item.pose.title.local).font(.strong(16)).multilineTextAlignment(.leading).lineLimit(2)
                            .padding(.leading, 14).padding(.trailing, 40).padding(.top, 12)
                    }
                }
                .overlay(alignment: wide && !left ? .topLeading : .topTrailing) {
                    if !open { Image(systemName: "lock.fill").font(.system(size: 15)).frame(width: 44).padding(.top, 46) }
                }
            .foregroundStyle(look.title)
            .frame(maxWidth: .infinity).frame(height: 210)
            .clipped()
            .overlay { if justPaid && item.pose == tapped { Rectangle().strokeBorder(.white, lineWidth: 6) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? item.pose.title.local : String(localized: "\(item.pose.title.local), locked"))
        .overlay(alignment: wide && !left ? .topLeading : .topTrailing) { heart(item.pose, ink: look.title) }
    }

    private func heart(_ pose: Pose, ink: Color) -> some View {
        Button {
            model.toggleHeart(pose)
        } label: {
            Image(systemName: model.hasHeart(pose) ? "heart.fill" : "heart").font(.system(size: 19, weight: .semibold))
                .foregroundStyle(ink).frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Heart for \(pose.title.local)")
        .accessibilityAddTraits(model.hasHeart(pose) ? .isSelected : [])
    }

    /// What the updates brought, the latest first.
    private var newPoses: some View {
        ForEach(model.catalog.sets.reversed()) { added in
            Headline(added.theme, 32)
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.navy)
            ForEach(PoseCard.rows(of: added.poses), id: \.first!.pose.id) { row in rowView(row) }
        }
    }

    private var openBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 20, weight: .bold))
            Text("Every pose is open").font(.strong(18))
            Spacer()
        }.foregroundStyle(Color.navy).padding(.horizontal, 20).frame(height: 60).background(Color.gold)
    }

    private var ownRows: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(Array(model.own.enumerated()), id: \.element.id) { i, pose in
                    Button { choose(pose) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(pose.title.local).font(.strong(15)).foregroundStyle(Color.navy)
                            Figure(pose: pose, outfit: .at(i % 2 == 0 ? 0 : 5)).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }.padding(12).frame(width: 140, height: 170).background(i % 2 == 0 ? Color.white : Color.blush)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Delete outline", systemImage: "trash", role: .destructive) { delete(pose) } }
                    .accessibilityAction(named: "Delete outline") { delete(pose) }
                }
            }
        }
    }

    private var working: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large).tint(.white)
            Text("Finding the person").font(.strong(18))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.navy.opacity(0.92).ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            IconButton(icon: "xmark", label: "Close", fill: .navyLight, ink: .white) { stopMaking() }.padding(.horizontal, 20).padding(.top, 8)
        }
    }

    private func choose(_ pose: Pose) {
        if model.choose(pose) { dismiss() } else {
            tapped = pose
            paywall = true
        }
    }

    private func delete(_ pose: Pose) {
        model.delete(pose)
        problem = model.takeProblem()
    }

    private func startPicking() {
        if model.access.canMakeOwnOutline { picking = true } else {
            tapped = nil
            paywall = true
        }
    }

    private func make(_ item: PhotosPickerItem) {
        making = Task {
            do {
                #if DEBUG
                await TestSetup.wait()
                #endif
                guard let data = try await item.loadTransferable(type: Data.self) else { throw OutlineError.unreadable }
                let result = try await OutlineMaker.make(from: data)
                if Task.isCancelled { return }
                made = MadeOutline(result: result)
            } catch {
                if Task.isCancelled { return }
                problem = (error as? OutlineError)?.errorDescription ?? OutlineError.unreadable.errorDescription
            }
            stopMaking()
        }
    }

    private func stopMaking() {
        making?.cancel()
        making = nil
        picked = nil
    }
}

/// Shows the new outline on the photo it came from.
struct OwnOutlineView: View {
    let result: OutlineMaker.Result
    let done: (_ again: Bool) -> Void
    @Environment(AppModel.self) private var model
    @State private var used = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: result.photo).resizable().scaledToFit()
                .overlay {
                    Canvas { context, size in
                        let k = size.width / result.photo.size.width
                        let path = result.path.applying(CGAffineTransform(scaleX: k, y: k))
                        context.stroke(path, with: .color(model.lineColor.edge), style: StrokeStyle(lineWidth: 11, lineJoin: .round))
                        context.stroke(path, with: .color(model.lineColor.color), style: StrokeStyle(lineWidth: 6, lineJoin: .round))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, 8)
                .accessibilityLabel("Your photo with the new outline")
            VStack(alignment: .leading, spacing: 10) {
                Headline("Here is your outline", 40)
                Text("Made on your iPhone. Your photo is not uploaded.").font(.plain(17))
                HStack(spacing: 10) {
                    Button("Use it") {
                        guard !used else { return }
                        used = true
                        model.keep(result)
                        problem = model.takeProblem()
                        if problem == nil { done(false) }
                    }.buttonStyle(BlockButton(fill: .navy, ink: .white))
                    Button("Pick another") { done(true) }.buttonStyle(BlockButton(fill: .white, ink: .navy))
                }.padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 12)
        }
        .foregroundStyle(Color.navy)
        .belowWindowButtons()
        .background(Color.lilac.ignoresSafeArea())
        // It is on the camera now, only not kept for the next start.
        .tells($problem) { done(false) }
        .steadyText()
    }
}
