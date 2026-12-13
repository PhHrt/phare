import PhareCore
import SwiftUI

/// Page Claude : autorisation, question à choix ou plan, en pleine largeur.
struct ClaudePageView: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest

    var body: some View {
        Group {
            if request.isPlan {
                WidePlanView(request: request)
            } else if request.isQuestion {
                QuestionCard(request: request)
            } else {
                PermissionCard(request: request) { decision in model.respondToPermission(request, decision) }
            }
        }
        .id(request.id)
        .frame(
            height: request.isPlan ? Layout.widePlan : max(model.permissionCardHeight - 8, Layout.permissionCard),
            alignment: .top)
    }
}

/// Demande courte de Claude en haut du Général : autorisation sur une ligne, ou question et ses choix côte à côte.
struct InlineClaudeCard: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest

    var body: some View {
        Group {
            if request.isQuestion, let question = request.questions.first {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        AgentCharacterView(mood: .curious)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(caption(question)).font(.system(size: 11, weight: .semibold)).foregroundStyle(
                                .secondary
                            ).lineLimit(1)
                            Text(question.question).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        countdown
                        Button {
                            model.answerInTerminal(request)
                        } label: {
                            Text("Terminal").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.glass)
                        .help("Répondre dans le terminal de Claude Code")
                    }
                    HStack(spacing: 8) {
                        ForEach(question.options, id: \.label) { option in
                            Button {
                                model.answerQuestions(request, [question.question: option.label])
                            } label: {
                                VStack(spacing: 0) {
                                    // L'île ne prend jamais le focus : sans couleur explicite, macOS grise le texte.
                                    Text(option.label).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                                        .foregroundStyle(.primary)
                                    if !option.description.isEmpty {
                                        Text(option.description).font(.system(size: 10.5)).foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 3)
                            }
                            .buttonStyle(.glass)
                            .help(option.description)
                        }
                    }
                }
                .frame(height: Layout.inlineQuestion, alignment: .top)
            } else {
                HStack(spacing: 10) {
                    AgentCharacterView(mood: .curious)
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            AgentDot(kind: request.agent, size: 6)
                            Text(
                                (request.isNotice
                                    ? String(localized: "\(request.agent.name) attend ton accord")
                                    : String(localized: "\(request.agent.productName) demande l'autorisation"))
                                    + (request.project.map { " · \($0)" } ?? ""))
                        }
                        .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                        Text(request.summary).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(
                            .middle)
                    }
                    Spacer(minLength: 8)
                    if request.isNotice {
                        // Gemini ne laisse pas répondre d'ici : on y retourne.
                        Button {
                            model.dismissNotice(request)
                        } label: {
                            Text("Ignorer").foregroundStyle(.primary)
                        }
                        .buttonStyle(.glass)
                        Button("Ouvrir le terminal") { model.openNotice(request) }
                            .buttonStyle(TintedGlassButtonStyle(tint: request.agent.tint))
                    } else {
                        Button {
                            model.respondToPermission(request, .deny)
                        } label: {
                            Text("Refuser").foregroundStyle(.primary)
                        }
                        .buttonStyle(.glass)
                        Button("Autoriser") { model.respondToPermission(request, .allow) }
                            .buttonStyle(TintedGlassButtonStyle(tint: .green))
                    }
                }
                .frame(height: Layout.inlinePermission)
            }
        }
        .controlSize(.regular)
        .id(request.id)
    }

    private var countdown: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            Text("\(request.remaining(at: ctx.date)) s")
                .font(.system(size: 11, design: .rounded)).monospacedDigit().foregroundStyle(.tertiary)
                .help("Ensuite, la question passe dans le terminal")
        }
    }

    private func caption(_ q: AgentQuestion) -> String {
        var parts = [String(localized: "\(request.agent.productName) demande")]
        if !q.header.isEmpty { parts.append(q.header) }
        if let project = request.project { parts.append(project) }
        return parts.joined(separator: " · ")
    }
}

/// Plan de Claude Code en pleine largeur : à gauche le titre et les décisions, à droite le plan à lire.
struct WidePlanView: View {
    @Environment(IslandModel.self) private var model
    let request: PermissionRequest
    @State private var revising = false
    @State private var feedback = ""
    @FocusState private var feedbackFocused: Bool

    private var plan: String { request.plan ?? "" }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AgentCharacterView(mood: .curious)
                    Text(
                        [String(localized: "Plan de Claude Code"), request.project].compactMap { $0 }.joined(
                            separator: " · ")
                    )
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(PlanMarkdown.title(plan))
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if revising {
                    TextField("Que faut-il changer ? (facultatif)", text: $feedback, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .lineLimit(2...3)
                        .focused($feedbackFocused)
                        .onSubmit(sendRevision)
                        .onExitCommand {
                            revising = false
                            model.endTextEntry()
                        }
                        .padding(8)
                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    button(String(localized: "Envoyer la remarque"), prominent: true, tint: .orange, run: sendRevision)
                } else {
                    button(String(localized: "Accepter le plan"), prominent: true, tint: .green) {
                        model.approvePlan(request)
                    }
                    button("Continuer à planifier", prominent: false) {
                        revising = true
                        model.beginTextEntry(.planFeedback)
                        DispatchQueue.main.async { feedbackFocused = true }
                    }
                }
                HStack(spacing: 8) {
                    Button {
                        model.answerInTerminal(request)
                    } label: {
                        Text("Terminal").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .help("Répondre dans Claude Code")
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text("\(request.remaining(at: ctx.date)) s")
                            .font(.system(size: 11, design: .rounded)).monospacedDigit().foregroundStyle(.tertiary)
                            .help("Ensuite, Claude Code demande lui-même")
                    }
                }
            }
            .frame(width: 220)
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(PlanMarkdown.blocks(plan).enumerated()), id: \.offset) { _, block in
                        PlanBlockView(block: block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
            }
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private func button(_ title: String, prominent: Bool, tint: Color? = nil, run: @escaping () -> Void) -> some View {
        Group {
            if prominent {
                Button(action: run) { Text(title).frame(maxWidth: .infinity) }
                    .buttonStyle(TintedGlassButtonStyle(tint: tint ?? .accentColor))
            } else {
                Button(action: run) { Text(title).foregroundStyle(.primary).frame(maxWidth: .infinity) }
                    .buttonStyle(.glass)
            }
        }
        .controlSize(.regular)
    }

    private func sendRevision() {
        model.revisePlan(request, feedback.trimmingCharacters(in: .whitespacesAndNewlines))
        model.endTextEntry()
    }
}
