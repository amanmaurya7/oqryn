import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main struct OqrynApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) private var delegate
    @StateObject private var model = AppModel()
    @AppStorage("appearance") private var appearance = Appearance.light
    var body: some Scene {
        WindowGroup("Oqryn") {
            WorkspaceView(model:model,engine:model.engine)
                .frame(minWidth:900,minHeight:620)
                .onAppear { delegate.model = model }
                .preferredColorScheme(appearance.colorScheme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width:1160,height:780)
        .commands {
            CommandGroup(replacing:.newItem) {
                Button("New Conversation") { model.newChat() }.keyboardShortcut("n")
                Button("Temporary Chat") { model.newChat(temporary:true) }.keyboardShortcut("n",modifiers:[.command,.shift])
            }
            CommandMenu("Oqryn") {
                Button("Search Chats") { model.screen = .chat; NotificationCenter.default.post(name:.focusSearch,object:nil) }.keyboardShortcut("f")
                Button("Release RAM") { model.releaseRAM() }.keyboardShortcut("r",modifiers:[.command,.shift])
                Button("Export Chat") { model.export() }.keyboardShortcut("e",modifiers:[.command,.shift])
                Button("Settings") { model.screen = .settings }.keyboardShortcut(",",modifiers:.command)
            }
        }
    }
}
extension Notification.Name { static let focusSearch = Notification.Name("AURAFocusSearch") }
@MainActor final class Delegate: NSObject, NSApplicationDelegate {
    weak var model: AppModel?
    var quitting = false
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if quitting { return .terminateNow }
        guard let model else { return .terminateNow }
        quitting = true
        Task {
            await model.shutdown()
            sender.reply(toApplicationShouldTerminate:true)
        }
        return .terminateLater
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps:true)
    }
}

struct OqrynMark: View {
    var size: CGFloat = 24
    var body: some View {
        Path(OqrynLogo.path(in:CGRect(x:0,y:0,width:size,height:size)))
            .stroke(Theme.accent,style:StrokeStyle(lineWidth:size*OqrynLogo.strokeWidth,lineCap:.round,lineJoin:.round))
            .frame(width:size,height:size)
            .accessibilityHidden(true)
    }
}
struct OqrynButton: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var prominent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size:13,weight:.medium))
            .foregroundStyle(prominent ? Color.white : Theme.ink)
            .padding(.horizontal,12).padding(.vertical,8)
            .background(prominent ? Theme.accent : Theme.card,in:RoundedRectangle(cornerRadius:8))
            .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(prominent ? .clear : Theme.line,lineWidth:1))
            .opacity(!enabled ? 0.46 : configuration.isPressed ? 0.74 : 1)
    }
}
struct QuietButton: ButtonStyle {
    var selected = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .background(selected || configuration.isPressed ? Theme.selected : .clear,in:RoundedRectangle(cornerRadius:8))
    }
}
struct Badge: View {
    let title: String
    var color: Color = Theme.muted
    var body: some View {
        Text(title).font(.system(size:11,weight:.medium)).foregroundStyle(color)
            .padding(.horizontal,8).padding(.vertical,4).background(color.opacity(0.09),in:Capsule())
    }
}
struct WorkspaceView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var engine: Engine
    @FocusState private var searching: Bool
    @State private var composing = true
    @State private var sidebarVisible = true
    @State private var confirmRelease = false
    @State private var confirmReset = false
    @State private var confirmDeleteChat: Conversation?
    @State private var rename = false
    @State private var renameText = ""
    @State private var fileImporter = false
    @State private var source: Evidence?
    var body: some View {
        HStack(spacing:0) {
            if sidebarVisible {
                sidebar.frame(width:252)
                Rectangle().fill(Theme.line).frame(width:1)
            }
            VStack(spacing:0) {
                topBar
                switch model.screen {
                case .chat: chat
                case .projects: ProjectsView(model:model)
                case .knowledge: KnowledgeView(model:model,importAction:{fileImporter = true},source:$source)
                case .memory: MemoryView(model:model)
                case .settings: SettingsView(model:model,engine:engine)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
        }
        .background(Theme.bg)
        .foregroundStyle(Theme.ink)
        .tint(Theme.accent)
        .alert("Oqryn",isPresented:Binding(get:{model.error != nil},set:{if !$0 { model.error = nil }})) { Button("OK") { model.error = nil } } message: { Text(model.error ?? "") }
        .confirmationDialog("Release RAM?",isPresented:$confirmRelease) {
            Button("Cancel response and release RAM",role:.destructive) { model.releaseRAM() }
            Button("Keep working",role:.cancel) {}
        } message: { Text("The current response or download will stop. Your saved conversations and facts will remain available.") }
        .confirmationDialog("Reset conversation context?",isPresented:$confirmReset) {
            Button("Reset context") { model.resetContext() }
        } message: { Text("Oqryn will begin with a fresh context while retaining saved messages.") }
        .confirmationDialog("Delete conversation?",isPresented:Binding(get:{confirmDeleteChat != nil},set:{if !$0 {confirmDeleteChat = nil}})) {
            Button("Delete",role:.destructive) { if let c = confirmDeleteChat {model.deleteChat(c)}; confirmDeleteChat = nil }
        }
        .confirmationDialog("Send conversation to \(model.provider.rawValue)?",isPresented:$model.showCloudConsent) {
            Button("Send to provider") { model.confirmCloud() }
            Button("Cancel",role:.cancel) {}
        } message:{ Text("This request sends the visible conversation to your selected API. Local indexed files, saved facts and project instructions are excluded.") }
        .alert("Rename conversation",isPresented:$rename) {
            TextField("Title",text:$renameText)
            Button("Save") { if !renameText.trimmingCharacters(in:.whitespaces).isEmpty {model.renameChat(renameText)} }
            Button("Cancel",role:.cancel){}
        }
        .fileImporter(isPresented:$fileImporter,allowedContentTypes:[.item],allowsMultipleSelection:true) { result in
            switch result { case .success(let urls): model.importFiles(urls); case .failure(let error): model.error = error.localizedDescription }
        }
        .sheet(item:$source) { value in
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Image(systemName:"doc.text.magnifyingglass").foregroundStyle(Theme.accent)
                    Text(value.name).font(.title2.bold())
                    Spacer()
                    Button("Done") {source = nil}.buttonStyle(OqrynButton())
                }
                Text(value.location).font(.caption).foregroundStyle(Theme.muted)
                ScrollView { Text(value.text).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading) }
            }.padding(28).frame(width:620,height:440).background(Theme.bg)
        }
        .onReceive(NotificationCenter.default.publisher(for:.focusSearch)) { _ in searching = true }
    }
    private var sidebar: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:9) {
                OqrynMark(size:24)
                Text("Oqryn").font(.system(size:26,weight:.medium,design:.serif))
                    .tracking(-0.6)
                Spacer()
            }.padding(.horizontal,8).padding(.top,32).padding(.bottom,8)
            Button { model.newChat() ; composing = true } label: {
                HStack(spacing:11) {
                    Image(systemName:"plus")
                        .font(.system(size:15,weight:.semibold))
                        .frame(width:28,height:28)
                        .foregroundStyle(.white)
                        .background(Theme.accent,in:RoundedRectangle(cornerRadius:8))
                    Text("New chat").font(.system(size:14,weight:.medium))
                    Spacer()
                    Text("⌘N").font(.system(size:11)).foregroundStyle(Theme.muted)
                }.padding(.horizontal,8).padding(.vertical,5)
            }.buttonStyle(QuietButton()).disabled(model.busy)
            HStack(spacing:11) {
                Image(systemName:"magnifyingglass").font(.system(size:14)).frame(width:20).foregroundStyle(Theme.muted)
                TextField("Search chats",text:$model.search).textFieldStyle(.plain).focused($searching)
                    .font(.system(size:13))
                if !model.search.isEmpty { Button {model.search = ""} label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).foregroundStyle(Theme.muted) }
            }.padding(.horizontal,10).padding(.vertical,8)
            VStack(spacing:2) {
                nav("Chats",icon:"bubble.left.and.bubble.right",screen:.chat)
                nav("Projects",icon:"folder",screen:.projects)
                nav("Knowledge",icon:"books.vertical",screen:.knowledge)
                nav("Memory",icon:"brain",screen:.memory)
            }
            Rectangle().fill(Theme.line).frame(height:1).padding(.vertical,3)
            Text("Workspace").font(.system(size:12,weight:.medium)).foregroundStyle(Theme.muted).padding(.horizontal,10)
            Menu {
                Button("Personal") {model.switchProject(nil)}
                ForEach(model.projects) { project in Button(project.name) {model.switchProject(project.id)} }
            } label: {
                HStack(spacing:8) {
                    Image(systemName:"square.stack").foregroundStyle(Theme.muted)
                    Text(model.currentProject?.name ?? "Personal").lineLimit(1)
                    Spacer()
                    Image(systemName:"chevron.up.chevron.down").font(.caption2).foregroundStyle(Theme.muted)
                }.font(.system(size:13)).padding(.horizontal,10).padding(.vertical,9)
                    .background(Theme.bg,in:RoundedRectangle(cornerRadius:8))
            }.menuStyle(.borderlessButton).disabled(model.busy || model.importing)
            Text("Recents").font(.system(size:12,weight:.medium)).foregroundStyle(Theme.muted).padding(.horizontal,10).padding(.top,3)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:2) {
                    ForEach(model.conversations) { conversation in
                        Button { model.choose(conversation) } label: {
                            HStack(spacing:8) {
                                Text(conversation.title).lineLimit(1).font(.system(size:13))
                                Spacer(minLength:0)
                            }.padding(.horizontal,10).padding(.vertical,9)
                        }.buttonStyle(QuietButton(selected:model.current?.id == conversation.id)).contextMenu {
                            Button("Delete",role:.destructive) {confirmDeleteChat = conversation}
                        }
                    }
                    if model.conversations.isEmpty { Text("No recent chats").font(.system(size:12)).foregroundStyle(Theme.muted).padding(.horizontal,10).padding(.vertical,8) }
                }
            }
            Spacer(minLength:0)
            Rectangle().fill(Theme.line).frame(height:1)
            nav("Settings",icon:"gearshape",screen:.settings)
            HStack(spacing:9) {
                Circle().fill(engine.status == "Sleeping" ? Theme.muted.opacity(0.6) : Theme.accent).frame(width:7,height:7)
                Text("Engine "+engine.status.lowercased()).font(.system(size:12)).foregroundStyle(Theme.muted)
                Spacer()
                if engine.loaded {Text("In RAM").font(.system(size:11)).foregroundStyle(Theme.accent)}
            }.padding(.horizontal,11).padding(.vertical,6)
            Text("Made by Aman")
                .font(.system(size:11,weight:.medium))
                .foregroundStyle(Theme.muted)
                .padding(.horizontal,11)
                .padding(.bottom,2)
        }.padding(.horizontal,13).padding(.bottom,13).background(Theme.side)
    }
    private func nav(_ label:String,icon:String,screen:Screen) -> some View {
        Button { model.screen = screen } label: {
            HStack(spacing:11) {
                Image(systemName:icon).font(.system(size:14)).frame(width:20).foregroundStyle(Theme.muted)
                Text(label).font(.system(size:14,weight:model.screen == screen ? .medium : .regular))
                Spacer()
            }.padding(.horizontal,10).padding(.vertical,9)
        }.buttonStyle(QuietButton(selected:model.screen == screen))
    }
    private var topBar: some View {
        HStack(spacing:12) {
            Button {
                withAnimation(.easeInOut(duration:0.18)) { sidebarVisible.toggle() }
            } label: {
                Image(systemName:"sidebar.left").font(.system(size:15)).foregroundStyle(Theme.muted).frame(width:26,height:30)
            }.buttonStyle(.plain).help(sidebarVisible ? "Hide sidebar" : "Show sidebar")
            if model.screen == .chat {
                Text(model.title).font(.system(size:14,weight:.medium)).lineLimit(1).foregroundStyle(Theme.muted)
            } else {
                Text(model.currentProject?.name ?? "Personal workspace").font(.system(size:13)).foregroundStyle(Theme.muted)
            }
            Spacer()
            if model.screen == .chat {
                Button {
                    model.newChat(temporary:true); composing = true
                } label: {
                    Image(systemName:"eye.slash").font(.system(size:15)).foregroundStyle(model.temporary ? Theme.accent : Theme.muted)
                        .frame(width:27,height:30)
                }.buttonStyle(.plain).disabled(model.busy).help("Temporary chat")
            }
            Button { if model.busy || model.downloading { confirmRelease = true } else { model.releaseRAM() } } label: {
                Label("Release RAM",systemImage:"memorychip")
            }.buttonStyle(OqrynButton())
            if model.screen == .chat {
                Menu {
                    Button("New temporary chat") {model.newChat(temporary:true)}
                    Button("Rename") {renameText = model.title; rename = true}.disabled(model.current == nil)
                    Button("Reset context") {confirmReset = true}.disabled(model.busy)
                    Button("Export Markdown") {model.export()}.disabled(model.messages.isEmpty)
                    Button("Delete conversation",role:.destructive) {confirmDeleteChat = model.current}.disabled(model.current == nil || model.busy)
                } label:{Image(systemName:"ellipsis").font(.system(size:16)).foregroundStyle(Theme.muted).frame(width:22)}.menuStyle(.borderlessButton)
            }
        }
        .padding(.horizontal,sidebarVisible ? 22 : 86).padding(.top,20).padding(.bottom,12)
    }
    private var chat: some View {
        VStack(spacing:0) {
            if model.messages.isEmpty {
                GeometryReader { geometry in
                    ScrollView {
                        VStack(spacing:0) {
                            Spacer(minLength:32)
                            VStack(alignment:.leading,spacing:23) {
                                HStack(spacing:14) {
                                    OqrynMark(size:36)
                                    Text(model.temporary ? "A private conversation" : "How can I help?")
                                        .font(.system(size:41,weight:.regular,design:.serif))
                                        .tracking(-1.4)
                                        .fixedSize(horizontal:false,vertical:true)
                                }
                                if model.temporary {
                                    Text("This conversation will disappear when you leave it.").font(.system(size:14)).foregroundStyle(Theme.muted)
                                }
                                composer
                                HStack(spacing:9) {
                                    suggestion("Analyze a document",icon:"doc.text",prompt:"Explain my uploaded document with citations.")
                                    suggestion("Write code",icon:"chevron.left.forwardslash.chevron.right",prompt:"Help me plan and implement a Swift feature.")
                                    suggestion("Brainstorm",icon:"lightbulb",prompt:"Help me brainstorm some ideas.")
                                }
                            }.frame(maxWidth:700).padding(.horizontal,30)
                            Spacer(minLength:90)
                        }.frame(minHeight:geometry.size.height).frame(maxWidth:.infinity)
                    }
                }
            } else {
                ScrollViewReader { reader in
                    ScrollView {
                        LazyVStack(alignment:.leading,spacing:27) {
                            if let current = model.current, model.messages.count >= 500 {
                                Button("Load earlier messages") { model.loadOlder() }.buttonStyle(OqrynButton()).id(current.id)
                            }
                            ForEach(model.messages) { message in
                                MessageView(message:message,isLast:message.id == model.messages.last?.id,busy:model.busy,edit:{model.edit(message)},regenerate:{model.regenerate()},remember:{
                                    model.saveFact(.init(id:UUID().uuidString,text:message.text,source:"Manually saved from "+model.title,created:Date().timeIntervalSince1970))
                                },canRemember:!model.temporary,showSource:{source = $0})
                            }
                            if model.busy { HStack(spacing:9) { ProgressView().controlSize(.small); Text(engine.status == "Starting" ? "Starting local engine…" : "Thinking…").font(.system(size:13)).foregroundStyle(Theme.muted) }.padding(.leading,4) }
                            Color.clear.frame(height:8).id("bottom")
                        }.padding(.horizontal,30).padding(.vertical,22).frame(maxWidth:750)
                        .frame(maxWidth:.infinity)
                    }.onChange(of:model.messages.count) { _,_ in withAnimation(.easeOut(duration:0.15)){reader.scrollTo("bottom",anchor:.bottom)} }
                    .onChange(of:model.messages.last?.text) { _,_ in if model.busy {reader.scrollTo("bottom",anchor:.bottom)} }
                }
                VStack(spacing:9) {
                    composer
                    Text(model.provider == .local ? "Responses are generated locally and may contain errors." : "Responses are generated by your selected cloud provider.")
                        .font(.system(size:11)).foregroundStyle(Theme.muted)
                }.padding(.horizontal,30).padding(.bottom,15).frame(maxWidth:750)
                    .frame(maxWidth:.infinity)
            }
        }
    }
    private func suggestion(_ title:String,icon:String,prompt:String) -> some View {
        Button {model.input = prompt; composing = true} label:{
            HStack(spacing:7) {
                Image(systemName:icon).font(.system(size:13)).foregroundStyle(Theme.muted)
                Text(title).font(.system(size:12,weight:.medium)).foregroundStyle(Theme.muted)
            }.padding(.horizontal,13).padding(.vertical,9)
                .background(Theme.bg,in:RoundedRectangle(cornerRadius:8))
                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Theme.line,lineWidth:1))
        }.buttonStyle(.plain)
    }
    private var composer: some View {
        VStack(alignment:.leading,spacing:10) {
            if model.temporary { Label("Temporary chat",systemImage:"eye.slash").font(.caption).foregroundStyle(Theme.accent) }
            if model.provider == .local, let selected = model.selectedLocalModel, !model.modelAvailable {
                HStack(spacing:10) {
                    Image(systemName:"arrow.down.circle").foregroundStyle(Theme.muted)
                    Text(model.downloadingTag == selected.id ? engine.progress.isEmpty ? "Downloading "+selected.name+"…" : engine.progress : selected.name+" requires a download.")
                        .font(.system(size:12)).foregroundStyle(Theme.muted)
                    Spacer()
                    if model.downloadingTag == selected.id {
                        Button("Cancel") {model.cancelDownload()}.buttonStyle(.plain).foregroundStyle(Theme.accent)
                    } else {
                        Button("Download"+(selected.downloadSize.isEmpty ? "" : " · "+selected.downloadSize)) {model.download(selected.id)}
                            .buttonStyle(OqrynButton()).disabled(!model.canSwitchModel || model.busy)
                    }
                }.padding(8).background(Theme.bubble,in:RoundedRectangle(cornerRadius:8))
            }
            if let image = model.imageURL {
                HStack { Label(image.lastPathComponent,systemImage:"photo"); Button {model.imageURL = nil} label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain) }.font(.caption)
                    .padding(8).background(Theme.bubble,in:RoundedRectangle(cornerRadius:7))
            }
            PromptEditor(text:$model.input,focusRequested:$composing,onSend:{model.send()})
                .frame(height:model.messages.isEmpty ? 100 : 73)
                .overlay(alignment:.topLeading) { if model.input.isEmpty {Text(model.messages.isEmpty ? "What would you like to work on?" : "Reply to Oqryn…").font(.system(size:16)).foregroundStyle(Theme.muted).padding(.top,7).padding(.leading,5).allowsHitTesting(false)} }
            HStack(spacing:9) {
                Menu {
                    Button("Index local documents") {fileImporter = true}.disabled(model.temporary || model.importing)
                    Button("Attach an image for this message") {
                        let p = NSOpenPanel(); p.allowedContentTypes = [.image]
                        if p.runModal() == .OK {model.imageURL = p.url}
                    }.disabled(model.selectedLocalModel?.vision != true)
                } label:{Image(systemName:"plus").font(.system(size:17,weight:.medium)).foregroundStyle(Theme.muted).frame(width:24,height:27)}
                    .menuStyle(.borderlessButton).help("Attach files")
                Menu {
                    Toggle("Use document knowledge",isOn:$model.useKnowledge)
                    Toggle("Use saved memory",isOn:$model.useMemory)
                    Toggle("Deep reasoning",isOn:$model.thinking).disabled(model.selectedLocalModel?.thinking != true)
                    Button("Reset context") {confirmReset = true}
                } label:{Image(systemName:"slider.horizontal.3").font(.system(size:15)).foregroundStyle(Theme.muted).frame(width:24,height:27)}
                    .menuStyle(.borderlessButton).help("Context and reasoning")
                if model.importing {ProgressView().controlSize(.small); Text("Indexing…").font(.caption)}
                Spacer()
                Menu {
                    Section("Local models") {
                        ForEach(model.localModels) { local in
                            Button {
                                model.selectLocalModel(local.id)
                            } label: {
                                let installed = engine.installedModels.contains(local.id)
                                let selected = model.provider == .local && model.model == local.id
                                if selected { Label(local.name+(installed ? "" : " · Download required"),systemImage:"checkmark") }
                                else { Text(local.name+(installed ? "" : " · Download required")) }
                            }
                        }
                        Button("No model · unload RAM") {model.selectLocalModel("")}
                    }
                    Section("Cloud providers") {
                        ForEach(Provider.allCases.filter {$0 != .local}) { provider in
                            Button { model.selectProvider(provider) } label: {
                                if model.provider == provider { Label(provider.rawValue,systemImage:"checkmark") } else { Text(provider.rawValue) }
                            }
                        }
                    }
                    Divider()
                    Button("Manage models") {model.screen = .settings}
                } label: {
                    HStack(spacing:6) {
                        if model.switchingModel { ProgressView().controlSize(.mini) }
                        Text(model.provider == .local ? model.selectedLocalModel?.name ?? "Select model" : model.model)
                            .lineLimit(1).font(.system(size:13,weight:.medium))
                        if model.provider == .local && model.selectedLocalModel != nil {
                            Text("Local").font(.system(size:11)).foregroundStyle(Theme.muted)
                        }
                        Image(systemName:"chevron.down").font(.system(size:10)).foregroundStyle(Theme.muted)
                    }
                }.menuStyle(.borderlessButton).disabled(!model.canSwitchModel)
                if model.busy {
                    Button {model.stop()} label:{Image(systemName:"stop.fill").font(.system(size:13,weight:.semibold)).frame(width:15,height:17)}.buttonStyle(OqrynButton(prominent:true)).help("Stop response")
                } else {
                    Button {model.send()} label:{Image(systemName:"arrow.up").font(.system(size:16,weight:.semibold)).frame(width:15,height:17)}
                        .buttonStyle(OqrynButton(prominent:true)).disabled(!model.canSend).help("Send (Return) · Shift-Return for a new line")
                }
            }.font(.system(size:12))
        }.padding(15).background(Theme.card,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).strokeBorder(Theme.line,lineWidth:1))
            .shadow(color:Theme.ink.opacity(0.055),radius:12,x:0,y:4)
        .onAppear { composing = true }
    }
}
struct MessageView: View {
    let message: Message
    let isLast: Bool
    let busy: Bool
    let edit: () -> Void
    let regenerate: () -> Void
    let remember: () -> Void
    let canRemember: Bool
    let showSource: (Evidence) -> Void
    var body: some View {
        if message.role == "user" {
            HStack(alignment:.top,spacing:0) {
                Spacer(minLength:55)
                VStack(alignment:.trailing,spacing:9) {
                    Text(message.text)
                        .textSelection(.enabled)
                        .font(.system(size:15))
                        .lineSpacing(4)
                        .padding(.horizontal,18).padding(.vertical,14)
                        .background(Theme.bubble,in:RoundedRectangle(cornerRadius:16))
                        .frame(maxWidth:570,alignment:.trailing)
                    HStack(spacing:14) {
                        copyButton
                        Button(action:edit){Image(systemName:"pencil")}.buttonStyle(.plain).disabled(busy).help("Edit and resend")
                        if canRemember { Button(action:remember){Image(systemName:"brain")}.buttonStyle(.plain).disabled(busy).help("Save as a personal fact") }
                    }.font(.system(size:12)).foregroundStyle(Theme.muted)
                }
            }
        } else {
            VStack(alignment:.leading,spacing:13) {
                HStack(spacing:8) {
                    OqrynMark(size:21)
                    Text("Oqryn").font(.system(size:14,weight:.medium))
                }
                MarkdownBody(text:message.text)
                if !message.sources.isEmpty {
                    Text("Sources").font(.system(size:12,weight:.medium)).foregroundStyle(Theme.muted)
                    ForEach(Array(message.sources.enumerated()),id:\.element.id) { index,source in
                        Button {showSource(source)} label:{
                            HStack(spacing:9) {
                                Text("\(index+1)").font(.system(size:11,weight:.medium)).foregroundStyle(Theme.accent)
                                    .frame(width:24,height:24).background(Theme.accentSoft,in:RoundedRectangle(cornerRadius:6))
                                Text(source.citation).lineLimit(1).font(.system(size:12))
                                Spacer()
                                Image(systemName:"arrow.up.right").foregroundStyle(Theme.muted)
                            }.padding(8).background(Theme.card,in:RoundedRectangle(cornerRadius:8))
                                .overlay(RoundedRectangle(cornerRadius:8).strokeBorder(Theme.line,lineWidth:1))
                        }.buttonStyle(.plain)
                    }
                }
                HStack(spacing:14) {
                    copyButton
                    if isLast {
                        Button(action:regenerate){Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).disabled(busy).help("Regenerate")
                    }
                    Spacer()
                }.font(.system(size:13)).foregroundStyle(Theme.muted).padding(.top,2)
            }.frame(maxWidth:.infinity,alignment:.leading)
        }
    }
    private var copyButton: some View {
        Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(message.text,forType:.string) } label:{Image(systemName:"doc.on.doc")}
            .buttonStyle(.plain).help("Copy")
    }
}
struct MarkdownBody: View {
    let text:String
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            ForEach(Array(text.components(separatedBy:"```").enumerated()),id:\.offset) { index,content in
                if index % 2 == 1 {
                    let lines = content.split(separator:"\n",omittingEmptySubsequences:false)
                    let language = lines.first.map(String.init) ?? ""
                    let code = lines.dropFirst().joined(separator:"\n")
                    VStack(alignment:.leading,spacing:8) {
                        HStack {
                            Text(language.isEmpty ? "CODE" : language.uppercased()).font(.system(size:10,design:.monospaced)).foregroundStyle(Theme.muted)
                            Spacer()
                            Button {NSPasteboard.general.clearContents();NSPasteboard.general.setString(code,forType:.string)} label:{Label("Copy",systemImage:"doc.on.doc")}.buttonStyle(.plain).font(.caption)
                        }
                        Divider()
                        ScrollView(.horizontal) {Text(code).font(.system(size:13,design:.monospaced)).textSelection(.enabled).lineSpacing(4)}
                    }.padding(14).background(Theme.card,in:RoundedRectangle(cornerRadius:10))
                        .overlay(RoundedRectangle(cornerRadius:10).strokeBorder(Theme.line,lineWidth:1))
                } else if !content.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
                    Text((try? AttributedString(markdown:content,options:.init(interpretedSyntax:.inlineOnlyPreservingWhitespace))) ?? AttributedString(content))
                        .font(.system(size:17,weight:.regular,design:.serif)).lineSpacing(6).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                }
            }
        }
    }
}
