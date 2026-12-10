import SwiftUI

struct StudioRootView: View {
    @StateObject private var store = StudioProjectStore()
    @State private var activeProject: StudioProject?

    var body: some View {
        NavigationStack {
            ProjectLibraryView(store: store) { project in
                activeProject = project
            }
            .navigationDestination(item: $activeProject) { project in
                AnimationEditorView(project: project) { updated in
                    store.update(updated)
                }
            }
        }
        .tint(StudioTheme.accent)
    }
}

struct ProjectLibraryView: View {
    @ObservedObject var store: StudioProjectStore
    let openProject: (StudioProject) -> Void
    @State private var showingNewProject = false

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        ZStack {
            StudioTheme.background.ignoresSafeArea()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    welcomeCard
                    HStack(alignment: .lastTextBaseline) {
                        Text("Мои проекты")
                            .font(.system(size: 22, weight: .bold, design: .rounded))
                            .foregroundStyle(StudioTheme.text)
                        Spacer()
                        Text("\(store.projects.count) проекта")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(StudioTheme.secondary)
                    }
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(store.projects) { project in
                            ProjectCard(
                                project: project,
                                action: { openProject(project) },
                                duplicate: { store.duplicate(project) },
                                delete: { store.delete(project) }
                            )
                        }
                        NewProjectCard { showingNewProject = true }
                    }
                    footerNote
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showingNewProject) {
            NewProjectSheet { project in
                store.add(project)
                showingNewProject = false
                openProject(project)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(StudioTheme.accent)
                Image(systemName: "scribble.variable")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(StudioTheme.background)
            }
            .frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text("KOMA")
                    .font(.system(size: 16, weight: .black, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(StudioTheme.text)
                Text("ANIMATION STUDIO")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .tracking(1.8)
                    .foregroundStyle(StudioTheme.secondary)
            }
            Spacer()
            Button {} label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(StudioTheme.secondary)
                    .frame(width: 42, height: 42)
                    .background(StudioTheme.surface, in: Circle())
            }
            .accessibilityLabel("Настройки")
        }
    }

    private var welcomeCard: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                Text("ТВОЯ ИДЕЯ —\nКАДР ЗА КАДРОМ")
                    .font(.system(size: 21, weight: .black, design: .rounded))
                    .lineSpacing(1)
                    .foregroundStyle(StudioTheme.text)
                Text("Рисуй движение. Настраивай каждый момент.")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(StudioTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button { showingNewProject = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus")
                        Text("Новый проект")
                    }
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(StudioTheme.background)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 11)
                    .background(StudioTheme.accent, in: Capsule())
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                Circle().fill(StudioTheme.violet.opacity(0.14)).frame(width: 126, height: 126)
                Circle().stroke(StudioTheme.violet.opacity(0.35), lineWidth: 1).frame(width: 110, height: 110)
                Image(systemName: "play.rectangle.on.rectangle.fill")
                    .font(.system(size: 43, weight: .light))
                    .foregroundStyle(StudioTheme.violet)
                    .rotationEffect(.degrees(-9))
                Image(systemName: "sparkle")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(StudioTheme.accent)
                    .offset(x: 48, y: -40)
            }
            .frame(width: 130, height: 155)
            .clipped()
        }
        .padding(.leading, 20)
        .padding(.vertical, 18)
        .padding(.trailing, 10)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x24232F), StudioTheme.surface], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .overlay(RoundedRectangle(cornerRadius: 24).stroke(StudioTheme.border, lineWidth: 1))
    }

    private var footerNote: some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.icloud")
                .foregroundStyle(StudioTheme.accent)
            Text("Проекты сохраняются на этом устройстве")
                .foregroundStyle(StudioTheme.secondary)
        }
        .font(.system(size: 11, weight: .medium))
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }
}

private struct ProjectCard: View {
    let project: StudioProject
    let action: () -> Void
    let duplicate: () -> Void
    let delete: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 11) {
                ZStack(alignment: .topTrailing) {
                    ArtworkPreview(kind: project.artwork)
                        .aspectRatio(1.24, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    HStack(spacing: 4) {
                        Circle().fill(StudioTheme.accent).frame(width: 5, height: 5)
                        Text("\(project.frameCount) к")
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: Capsule())
                    .padding(8)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(project.title)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.text)
                        .lineLimit(1)
                    Text(project.updatedLabel)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(StudioTheme.secondary)
                }
            }
            .padding(10)
            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(StudioTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button("Дублировать проект", systemImage: "plus.square.on.square", action: duplicate)
            Button("Экспортировать", systemImage: "square.and.arrow.up") {}
            Divider()
            Button("Удалить проект", systemImage: "trash", role: .destructive, action: delete)
        }
    }
}

private struct NewProjectCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 15).fill(StudioTheme.raised.opacity(0.65))
                    Image(systemName: "plus")
                        .font(.system(size: 25, weight: .medium))
                        .foregroundStyle(StudioTheme.accent)
                }
                .aspectRatio(1.24, contentMode: .fit)
                VStack(spacing: 4) {
                    Text("Новая сцена")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundStyle(StudioTheme.text)
                    Text("Чистый холст")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(StudioTheme.secondary)
                }
            }
            .padding(10)
            .background(StudioTheme.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(StudioTheme.border, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
        }
        .buttonStyle(.plain)
    }
}

private struct NewProjectSheet: View {
    let create: (StudioProject) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var title = "Новая анимация"
    @State private var preset: CanvasPreset = .landscape
    @State private var frameRate = 12

    var body: some View {
        NavigationStack {
            ZStack {
                StudioTheme.background.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Название проекта")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(StudioTheme.secondary)
                        TextField("Например, «Прыжок»", text: $title)
                            .font(.system(size: 16, weight: .medium))
                            .padding(14)
                            .background(StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Формат холста")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(StudioTheme.secondary)
                        HStack(spacing: 9) {
                            ForEach(CanvasPreset.allCases) { option in
                                Button { preset = option } label: {
                                    VStack(spacing: 8) {
                                        Image(systemName: option == .landscape ? "rectangle" : option == .portrait ? "rectangle.portrait" : "square")
                                            .font(.system(size: 19, weight: .medium))
                                        Text(option.rawValue).font(.system(size: 12, weight: .bold))
                                    }
                                    .foregroundStyle(preset == option ? StudioTheme.accent : StudioTheme.secondary)
                                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                                    .background(preset == option ? StudioTheme.accent.opacity(0.09) : StudioTheme.surface, in: RoundedRectangle(cornerRadius: 14))
                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(preset == option ? StudioTheme.accent.opacity(0.55) : StudioTheme.border, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Частота кадров")
                                .font(.system(size: 12, weight: .semibold)).foregroundStyle(StudioTheme.secondary)
                            Text("Чем выше FPS, тем плавнее движение")
                                .font(.system(size: 10)).foregroundStyle(StudioTheme.muted)
                        }
                        Spacer()
                        Picker("FPS", selection: $frameRate) {
                            Text("8").tag(8); Text("12").tag(12); Text("24").tag(24)
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 142)
                    }
                    Spacer(minLength: 0)
                    Button {
                        let size = preset.pixelSize
                        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        create(StudioProject(title: name.isEmpty ? "Новая анимация" : name, frameCount: 1, frameRate: frameRate, canvasWidth: size.width, canvasHeight: size.height, artwork: .blank))
                    } label: {
                        Text("Создать проект")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(StudioTheme.background)
                            .frame(maxWidth: .infinity).padding(.vertical, 15)
                            .background(StudioTheme.accent, in: Capsule())
                    }
                }
                .padding(22)
            }
            .navigationTitle("Новый проект")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Готово") { dismiss() }.foregroundStyle(StudioTheme.secondary)
                }
            }
        }
        .tint(StudioTheme.accent)
    }
}
