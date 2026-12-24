import PhotosUI
import SwiftUI

struct PoseListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var group: PoseGroup?
    @State private var tapped: Pose?
    @State private var paywall = false
    @State private var settings = false
    @State private var justPaid: Bool
    @State private var picking = false
    @State private var picked: PhotosPickerItem?
    @State private var making = false
    @State private var made: MadeOutline?

    init(justPaid: Bool = false, tapped: Pose? = nil) {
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
                        if group == nil, !model.own.isEmpty { ownRows }
                        ForEach(rows, id: \.first!.pose.id) { row in rowView(row) }
                    }
                }
                .onChange(of: justPaid) { _, now in
                    guard now, let tapped, let row = rows.first(where: { $0.contains { $0.pose == tapped } }) else { return }
                    withAnimation { proxy.scrollTo(row.first!.pose.id, anchor: .center) }
                }
                .onChange(of: group) { if let first = rows.first?.first { proxy.scrollTo(first.pose.id, anchor: .top) } }
            }
        }
        .background(Color.navy.ignoresSafeArea())
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .steadyText()
        .overlay { if making { working } }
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
    }

    private var header: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Headline("Poses", 32).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Button(action: startPicking) {
                    HStack(spacing: 6) { Image(systemName: "photo"); Text("My photo").lineLimit(1).fixedSize() }.font(.strong(16)).foregroundStyle(Color.navy)
                        .padding(.horizontal, 12).frame(height: 44).background(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy a pose from my photo")
                IconButton(icon: "gearshape", label: "Settings", fill: .navyLight, ink: .white) { settings = true }
                IconButton(icon: "xmark", label: "Close", fill: .navyLight, ink: .white) { dismiss() }
            }
            HStack {
                tab("All", nil)
                ForEach(PoseGroup.allCases) { g in
                    Spacer(minLength: 0)
                    tab(g.title, g)
                }
            }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 4)
    }

    private func tab(_ title: String, _ value: PoseGroup?) -> some View {
        Button { group = value } label: {
            Text(title).font(group == value ? .strong(17) : .plain(17)).opacity(group == value ? 1 : 0.78)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value == .two ? "Two people" : title)
        .accessibilityAddTraits(group == value ? .isSelected : [])
    }

    // One wide card, then two rows of two, over and over.
    struct Item { let pose: Pose; let index: Int }
    private var rows: [[Item]] {
        let items = model.catalog.poses(in: group).enumerated().map { Item(pose: $1, index: $0) }
        var out: [[Item]] = [], i = 0
        while i < items.count {
            let take = i % 5 == 0 ? 1 : 2
            out.append(Array(items[i..<min(i + take, items.count)]))
            i += take
        }
        return out
    }

    @ViewBuilder private func rowView(_ row: [Item]) -> some View {
        if row.count == 1, let item = row.first {
            card(item, wide: true)
        } else {
            HStack(spacing: 0) { ForEach(row, id: \.pose.id) { card($0, wide: false) } }
        }
    }

    private func card(_ item: Item, wide: Bool) -> some View {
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
                        Text(item.pose.title).font(.strong(16)).multilineTextAlignment(.leading).lineLimit(2)
                            .padding(.leading, 14).padding(.trailing, 40).padding(.top, 12)
                    }
                }
                .overlay(alignment: wide && !left ? .topLeading : .topTrailing) {
                    if !open { Image(systemName: "lock.fill").font(.system(size: 15)).padding(14) }
                }
            .foregroundStyle(look.title)
            .frame(maxWidth: .infinity).frame(height: 210)
            .clipped()
            .overlay { if justPaid && item.pose == tapped { Rectangle().strokeBorder(.white, lineWidth: 6) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.pose.title + (open ? "" : ", locked"))
    }

    private var openBanner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 20, weight: .bold))
            Text("All 100 poses are open").font(.strong(18))
            Spacer()
        }.foregroundStyle(Color.navy).padding(.horizontal, 20).frame(height: 60).background(Color.gold)
    }

    private var ownRows: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 0) {
                ForEach(Array(model.own.enumerated()), id: \.element.id) { i, pose in
                    Button { choose(pose) } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(pose.title).font(.strong(15)).foregroundStyle(Color.navy)
                            Figure(pose: pose, outfit: .at(i % 2 == 0 ? 0 : 5)).frame(maxWidth: .infinity, maxHeight: .infinity)
                        }.padding(12).frame(width: 140, height: 170).background(i % 2 == 0 ? Color.white : Color.blush)
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button("Delete outline", systemImage: "trash", role: .destructive) { model.delete(pose) } }
                    .accessibilityAction(named: "Delete outline") { model.delete(pose) }
                }
            }
        }
    }

    private var working: some View {
        VStack(spacing: 16) {
            ProgressView().controlSize(.large).tint(.white)
            Text("Finding the person").font(.strong(18))
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.navy.opacity(0.92).ignoresSafeArea())
    }

    private func choose(_ pose: Pose) {
        if model.access.canUse(pose) {
            model.select(pose)
            dismiss()
        } else {
            tapped = pose
            paywall = true
        }
    }

    private func startPicking() {
        if model.access.canMakeOwnOutline { picking = true } else {
            tapped = nil
            paywall = true
        }
    }

    private func make(_ item: PhotosPickerItem) {
        making = true
        Task {
            defer { making = false; picked = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else { throw OutlineError.unreadable }
                made = MadeOutline(result: try await OutlineMaker.make(from: data))
            } catch {
                model.problem = (error as? OutlineError)?.errorDescription ?? OutlineError.unreadable.errorDescription
            }
        }
    }
}

/// Shows the new outline on the photo it came from.
struct OwnOutlineView: View {
    let result: OutlineMaker.Result
    let done: (_ again: Bool) -> Void
    @Environment(AppModel.self) private var model
    @State private var used = false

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
                        done(false)
                    }.buttonStyle(BlockButton(fill: .navy, ink: .white))
                    Button("Pick another") { done(true) }.buttonStyle(BlockButton(fill: .white, ink: .navy))
                }.padding(.top, 8)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 12)
        }
        .foregroundStyle(Color.navy)
        .background(Color.lilac.ignoresSafeArea())
        .steadyText()
    }
}
