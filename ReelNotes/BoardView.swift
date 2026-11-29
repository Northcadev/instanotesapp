import SwiftUI
import UIKit

/// The dotted moodboard: the reel sits in the middle, sticky notes are pinned around it
/// and joined to it (or to each other) with pencil lines.
struct BoardView: View {
    let boardID: UUID

    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss

    // Canvas transform
    @State private var pan: CGSize = .zero
    @State private var scale: CGFloat = 1
    @State private var dragPanStart: CGSize?
    @State private var pinchStart: PinchStart?
    @State private var canvasSize: CGSize = .zero

    // Interaction
    @State private var noteDrag: NoteDrag?
    @State private var editingNoteID: UUID?
    @State private var lastColor: NoteColor = .yellow

    // Presentation
    @State private var showViewer = false
    @State private var reopenViewerAfterEditing = false
    @State private var webHolder = WebViewHolder()
    @State private var showMove = false
    @State private var showRename = false
    @State private var renameText = ""

    private struct PinchStart {
        var scale: CGFloat
        var pan: CGSize
        var location: CGPoint
    }

    private struct NoteDrag {
        var id: UUID
        var offset: CGSize
    }

    var body: some View {
        if let board = store.board(boardID) {
            boardScreen(board)
        } else {
            ContentUnavailableView("Board Not Found", systemImage: "questionmark.square.dashed")
        }
    }

    // MARK: - Screen

    private func boardScreen(_ board: Board) -> some View {
        GeometryReader { geo in
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                DotGridBackground(pan: pan, scale: scale)
                    .contentShape(Rectangle())
                    .gesture(panGesture)
                    .onTapGesture(coordinateSpace: .local) { location in
                        addNote(atScreen: location, center: center, board: board)
                    }

                boardLayer(board, center: center)
                    .scaleEffect(scale)
                    .offset(pan)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
            .simultaneousGesture(magnifyGesture(center: center))
            .onAppear { canvasSize = geo.size }
            .onChange(of: geo.size) { _, newSize in canvasSize = newSize }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .overlay {
            if let id = editingNoteID, let note = board.notes.first(where: { $0.id == id }) {
                NoteEditorOverlay(
                    text: textBinding(for: id),
                    color: note.color,
                    canBranch: !note.text.trimmed.isEmpty,
                    onColor: { color in
                        lastColor = color
                        store.updateNote(id, in: boardID) { $0.color = color }
                    },
                    onBranch: { branch(from: id) },
                    onDelete: {
                        editingNoteID = nil
                        withAnimation(.snappy) { store.deleteNote(id, in: boardID) }
                    },
                    onDone: finishEditing
                )
                .transition(.opacity)
            }
        }
        .safeAreaInset(edge: .top) {
            if board.deletedAt != nil {
                HStack {
                    Text("This board is in Recently Deleted.")
                    Spacer()
                    Button("Recover") { store.recover(boardID) }
                        .fontWeight(.semibold)
                }
                .font(.footnote)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.thinMaterial)
            }
        }
        .navigationTitle(titleBinding)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarTitleMenu {
            RenameButton()
        }
        .navigationBarBackButtonHidden(editingNoteID != nil)
        .toolbar(editingNoteID == nil ? .visible : .hidden, for: .bottomBar)
        .toolbar { toolbarContent(board) }
        .sheet(isPresented: $showViewer) {
            if let source = board.source {
                ReelViewer(source: source, holder: webHolder)
                    .tint(.notesAccent)
            }
        }
        .sheet(isPresented: $showMove) {
            MoveBoardSheet(boardID: boardID)
                .environment(store)
                .tint(.notesAccent)
        }
        .alert("Rename Board", isPresented: $showRename) {
            TextField("Title", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let title = renameText.trimmed
                if !title.isEmpty { store.updateBoard(boardID) { $0.title = title } }
            }
        }
        .onAppear {
            store.refreshMetadataIfNeeded(boardID)
            #if DEBUG
            // Used by the simulator screenshot workflow only.
            if ProcessInfo.processInfo.arguments.contains("-demoEditNote"), let first = board.notes.first {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { beginEditing(first.id) }
            }
            #endif
        }
        .onDisappear { finishEditing(restoreViewer: false) }
    }

    // MARK: - Board content (scaled + panned as one layer)

    private func boardLayer(_ board: Board, center: CGPoint) -> some View {
        let positions = notePositions(board)
        let coreSize = CoreCardView.size(for: board)
        let isDeleted = board.deletedAt != nil

        return ZStack {
            // Pencil lines sit underneath everything.
            ForEach(board.notes) { note in
                if let from = positions[note.id], let to = anchor(for: note.link, positions: positions) {
                    PencilLine(
                        from: CGPoint(x: center.x + from.x, y: center.y + from.y),
                        to: CGPoint(x: center.x + to.x, y: center.y + to.y),
                        seed: note.id.seed
                    )
                }
            }
            .allowsHitTesting(false)

            if board.source != nil {
                Text(board.displayTitle)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .frame(maxWidth: 280)
                    .position(x: center.x, y: center.y - coreSize.height / 2 - 30)
                    .allowsHitTesting(false)
            }

            CoreCardView(board: board)
                .onTapGesture {
                    if board.source != nil { showViewer = true }
                }
                .gesture(panGesture)
                .contextMenu { coreMenu(board) }
                .position(center)

            if board.notes.isEmpty && !isDeleted {
                Label("Tap anywhere on the board to add a sticky note", systemImage: "hand.tap")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(width: 260)
                    .multilineTextAlignment(.center)
                    .position(x: center.x, y: center.y + coreSize.height / 2 + 34)
                    .allowsHitTesting(false)
            }

            ForEach(board.notes) { note in
                let point = positions[note.id] ?? note.position
                StickyNoteView(note: note, isLifted: noteDrag?.id == note.id)
                    .onTapGesture {
                        guard !isDeleted else { return }
                        beginEditing(note.id)
                    }
                    .gesture(noteDragGesture(note.id, enabled: !isDeleted))
                    .contextMenu { noteMenu(note, in: board) }
                    .position(x: center.x + point.x, y: center.y + point.y)
                    .zIndex(noteDrag?.id == note.id ? 1 : 0)
            }
        }
    }

    private func notePositions(_ board: Board) -> [UUID: CGPoint] {
        var positions: [UUID: CGPoint] = [:]
        for note in board.notes {
            var point = note.position
            if let drag = noteDrag, drag.id == note.id {
                point.x += drag.offset.width
                point.y += drag.offset.height
            }
            positions[note.id] = point
        }
        return positions
    }

    private func anchor(for link: NoteLink, positions: [UUID: CGPoint]) -> CGPoint? {
        switch link {
        case .core: return .zero
        case .note(let id): return positions[id]
        case .free: return nil
        }
    }

    // MARK: - Gestures

    private var panGesture: some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .global)
            .onChanged { value in
                guard pinchStart == nil else {
                    dragPanStart = nil
                    return
                }
                if dragPanStart == nil {
                    dragPanStart = CGSize(width: pan.width - value.translation.width,
                                          height: pan.height - value.translation.height)
                }
                if let start = dragPanStart {
                    pan = CGSize(width: start.width + value.translation.width,
                                 height: start.height + value.translation.height)
                }
            }
            .onEnded { value in
                defer { dragPanStart = nil }
                guard pinchStart == nil, let start = dragPanStart else { return }
                // A little momentum, like scrolling.
                let flingX = (value.predictedEndTranslation.width - value.translation.width) * 0.45
                let flingY = (value.predictedEndTranslation.height - value.translation.height) * 0.45
                withAnimation(.smooth(duration: 0.45)) {
                    pan = CGSize(width: start.width + value.translation.width + flingX,
                                 height: start.height + value.translation.height + flingY)
                }
            }
    }

    private func magnifyGesture(center: CGPoint) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if pinchStart == nil {
                    pinchStart = PinchStart(scale: scale, pan: pan, location: value.startLocation)
                }
                guard let start = pinchStart else { return }
                let newScale = min(max(start.scale * value.magnification, 0.25), 3)
                // Keep the point under your fingers fixed while zooming.
                let canvasX = (start.location.x - center.x - start.pan.width) / start.scale
                let canvasY = (start.location.y - center.y - start.pan.height) / start.scale
                pan = CGSize(width: start.location.x - center.x - canvasX * newScale,
                             height: start.location.y - center.y - canvasY * newScale)
                scale = newScale
            }
            .onEnded { _ in
                pinchStart = nil
            }
    }

    private func noteDragGesture(_ id: UUID, enabled: Bool) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                guard enabled else { return }
                noteDrag = NoteDrag(id: id, offset: CGSize(width: value.translation.width / scale,
                                                           height: value.translation.height / scale))
            }
            .onEnded { value in
                guard enabled else { return }
                let dx = Double(value.translation.width / scale)
                let dy = Double(value.translation.height / scale)
                noteDrag = nil
                store.updateNote(id, in: boardID) {
                    $0.x += dx
                    $0.y += dy
                }
            }
    }

    // MARK: - Adding & editing notes

    private func addNote(atScreen location: CGPoint, center: CGPoint, board: Board) {
        guard board.deletedAt == nil, editingNoteID == nil else { return }
        let point = CGPoint(x: (location.x - center.x - pan.width) / scale,
                            y: (location.y - center.y - pan.height) / scale)
        createNote(at: point, link: .core)
    }

    private func addNoteFromToolbar(_ board: Board) {
        let point = freeSpot(near: .zero, awayFrom: CGPoint(x: -1, y: 1), in: board)
        createNote(at: point, link: .core)
        revealIfNeeded(point)
    }

    private func branch(from noteID: UUID) {
        guard let board = store.board(boardID),
              let parent = board.notes.first(where: { $0.id == noteID }) else { return }
        let grandparent = anchor(for: parent.link, positions: notePositions(board)) ?? .zero
        let point = freeSpot(near: parent.position, awayFrom: grandparent, in: board)
        if editingNoteID != nil { finishEditing(restoreViewer: false) }
        createNote(at: point, link: .note(noteID), color: parent.color)
        revealIfNeeded(point)
    }

    private func createNote(at point: CGPoint, link: NoteLink, color: NoteColor? = nil) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let id = store.addNote(to: boardID, at: point, link: link, color: color ?? lastColor)
        beginEditing(id)
    }

    private func beginEditing(_ id: UUID) {
        // The keyboard and the half-height viewer can't share the screen, so tuck the
        // viewer away while typing and bring it back (same slide, same spot) afterwards.
        if showViewer {
            showViewer = false
            reopenViewerAfterEditing = true
        }
        withAnimation(.snappy(duration: 0.2)) { editingNoteID = id }
    }

    private func finishEditing() {
        finishEditing(restoreViewer: true)
    }

    private func finishEditing(restoreViewer: Bool) {
        guard let id = editingNoteID else { return }
        withAnimation(.snappy(duration: 0.2)) { editingNoteID = nil }
        if let note = store.board(boardID)?.notes.first(where: { $0.id == id }), note.text.trimmed.isEmpty {
            store.deleteNote(id, in: boardID)
        }
        if restoreViewer && reopenViewerAfterEditing {
            reopenViewerAfterEditing = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                if editingNoteID == nil {
                    showViewer = true
                } else {
                    reopenViewerAfterEditing = true
                }
            }
        }
    }

    private func textBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { store.board(boardID)?.notes.first(where: { $0.id == id })?.text ?? "" },
            set: { newValue in store.updateNote(id, in: boardID) { $0.text = newValue } }
        )
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { store.board(boardID)?.title ?? "" },
            set: { newValue in store.updateBoard(boardID) { $0.title = newValue } }
        )
    }

    /// Finds an empty spot for a new note, fanning out from `origin` in the direction away from `parent`.
    private func freeSpot(near origin: CGPoint, awayFrom parent: CGPoint, in board: Board) -> CGPoint {
        var dx = origin.x - parent.x
        var dy = origin.y - parent.y
        if hypot(dx, dy) < 1 { dx = 0.7; dy = -0.7 }
        let baseAngle = atan2(dy, dx)
        let core = CoreCardView.size(for: board)
        let isOrigin = hypot(origin.x, origin.y) < 1
        let baseDistance: CGFloat = isOrigin ? max(core.width, core.height) / 2 + 120 : 200
        let offsets: [CGFloat] = [0, 0.45, -0.45, 0.9, -0.9, 1.35, -1.35, 1.8, -1.8, 2.4, -2.4, .pi]

        for ring in 0..<4 {
            for offset in offsets {
                let angle = baseAngle + offset
                let distance = baseDistance + CGFloat(ring) * 140
                let candidate = CGPoint(x: origin.x + cos(angle) * distance, y: origin.y + sin(angle) * distance)
                if isFree(candidate, in: board, core: core) { return candidate }
            }
        }
        return CGPoint(x: origin.x + cos(baseAngle) * baseDistance, y: origin.y + sin(baseAngle) * baseDistance)
    }

    private func isFree(_ point: CGPoint, in board: Board, core: CGSize) -> Bool {
        let half = StickyNoteView.side / 2
        if abs(point.x) < core.width / 2 + half + 12 && abs(point.y) < core.height / 2 + half + 12 {
            return false
        }
        return board.notes.allSatisfy { abs(CGFloat($0.x) - point.x) > 165 || abs(CGFloat($0.y) - point.y) > 165 }
    }

    /// Pans the board if a new note would land off screen.
    private func revealIfNeeded(_ point: CGPoint) {
        guard canvasSize != .zero else { return }
        let screenX = canvasSize.width / 2 + pan.width + point.x * scale
        let screenY = canvasSize.height / 2 + pan.height + point.y * scale
        let inset: CGFloat = 90
        let visible = screenX > inset && screenX < canvasSize.width - inset
            && screenY > inset && screenY < canvasSize.height - inset
        if !visible {
            withAnimation(.smooth) {
                pan = CGSize(width: -point.x * scale, height: -point.y * scale)
            }
        }
    }

    // MARK: - Menus

    @ViewBuilder
    private func coreMenu(_ board: Board) -> some View {
        if let source = board.source {
            Button {
                showViewer = true
            } label: {
                Label("Watch", systemImage: "play.rectangle")
            }
            Button {
                openURL(source.url)
            } label: {
                Label(source.kind == .link ? "Open Link" : "Open in Instagram", systemImage: "arrow.up.right.square")
            }
            Button {
                UIPasteboard.general.url = source.url
            } label: {
                Label("Copy Link", systemImage: "link")
            }
            Button {
                store.refreshMetadataIfNeeded(boardID, force: true)
            } label: {
                Label("Refresh Preview", systemImage: "arrow.clockwise")
            }
        }
        if board.deletedAt == nil {
            Button {
                addNoteFromToolbar(board)
            } label: {
                Label("Add Sticky Note", systemImage: "note.text.badge.plus")
            }
        }
    }

    @ViewBuilder
    private func noteMenu(_ note: StickyNote, in board: Board) -> some View {
        if board.deletedAt == nil {
            Button {
                beginEditing(note.id)
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button {
                branch(from: note.id)
            } label: {
                Label("Branch Off", systemImage: "arrow.triangle.branch")
            }

            Menu {
                ForEach(NoteColor.allCases) { color in
                    Button {
                        lastColor = color
                        store.updateNote(note.id, in: boardID) { $0.color = color }
                    } label: {
                        Label(color.name, systemImage: note.color == color ? "checkmark.circle.fill" : "circle.fill")
                    }
                }
            } label: {
                Label("Color", systemImage: "paintpalette")
            }

            Menu {
                Button {
                    store.updateNote(note.id, in: boardID) { $0.link = .core }
                } label: {
                    Label(board.source == nil ? "Main Idea" : "The Reel", systemImage: note.link == .core ? "checkmark" : "play.rectangle")
                }
                ForEach(board.notes.filter { $0.id != note.id }) { other in
                    Button {
                        store.updateNote(note.id, in: boardID) { $0.link = .note(other.id) }
                    } label: {
                        Label(other.text.trimmed.isEmpty ? "Empty note" : String(other.text.oneLine.prefix(40)),
                              systemImage: note.link == .note(other.id) ? "checkmark" : "note.text")
                    }
                }
                Button {
                    store.updateNote(note.id, in: boardID) { $0.link = .free }
                } label: {
                    Label("No Line", systemImage: note.link == .free ? "checkmark" : "line.diagonal")
                }
            } label: {
                Label("Connect To", systemImage: "link")
            }

            Divider()

            Button(role: .destructive) {
                withAnimation(.snappy) { store.deleteNote(note.id, in: boardID) }
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private func toolbarContent(_ board: Board) -> some ToolbarContent {
        if editingNoteID != nil {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { finishEditing() }
                    .fontWeight(.semibold)
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let source = board.source {
                        Button {
                            showViewer = true
                        } label: {
                            Label("Watch", systemImage: "play.rectangle")
                        }
                        Button {
                            openURL(source.url)
                        } label: {
                            Label(source.kind == .link ? "Open Link" : "Open in Instagram", systemImage: "arrow.up.right.square")
                        }
                        Button {
                            UIPasteboard.general.url = source.url
                        } label: {
                            Label("Copy Link", systemImage: "link")
                        }
                        Divider()
                    }
                    Button {
                        renameText = board.title
                        showRename = true
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button {
                        store.togglePin(boardID)
                    } label: {
                        Label(board.isPinned ? "Unpin Board" : "Pin Board", systemImage: board.isPinned ? "pin.slash" : "pin")
                    }
                    Button {
                        showMove = true
                    } label: {
                        Label("Move to Folder", systemImage: "folder")
                    }
                    Divider()
                    if board.deletedAt == nil {
                        Button(role: .destructive) {
                            store.moveToTrash(boardID)
                            dismiss()
                        } label: {
                            Label("Delete Board", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }

            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    addNoteFromToolbar(board)
                } label: {
                    Image(systemName: "note.text.badge.plus")
                }
                .accessibilityLabel("Add Sticky Note")
                .disabled(board.deletedAt != nil)

                Spacer()

                Button {
                    withAnimation(.smooth) {
                        pan = .zero
                        scale = 1
                    }
                } label: {
                    Image(systemName: "scope")
                }
                .accessibilityLabel("Re-center")

                Spacer()

                Button {
                    showViewer = true
                } label: {
                    Image(systemName: "play.rectangle")
                }
                .accessibilityLabel("Watch")
                .disabled(board.source == nil)

                Spacer()

                Button {
                    let folder: FolderFilter = board.folderID.map { .folder($0) } ?? .all
                    router.compose = ComposeRequest(folder: folder)
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .accessibilityLabel("New Board")
            }
        }
    }
}
