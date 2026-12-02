// AskCadeBubble.swift
//
// "Ask Cade" chat: a small circular bubble, bottom-right, on all pages,
// above the tab bar, with proper clearance — never overlapping the tabs or
// covering content. It never auto-opens, closes when done or when the user
// taps outside the panel, and can be turned off in Settings
// (coachChatEnabled). It is page-context-aware: it knows today's plan,
// yesterday's load, goals, and the page the user is on. It shrinks to a
// small faded dot while a workout is live.
//
// KEYBOARD RULE: the app shell must not ride up when the keyboard opens.
// Only the chat panel pops above the keyboard, so the panel tracks the
// keyboard height itself and offsets by it; the rest of the shell stays put.
//
// PROTOTYPE NOTE: the chat UI, context gathering, and panel behaviour here
// are real. The reply engine is a clearly-marked prototype — it answers
// from the page context and the stored plan with short, honest lines and
// says so when there is not enough data. A live Cade conversational engine
// plugs in at `AskCadeChatPanel.reply(for:context:)`; nothing here pretends
// to be that engine.

import SwiftUI
import Combine

// MARK: - Keyboard height tracking (chat panel only)

/// Publishes the current keyboard height so only the chat panel moves.
final class KeyboardHeightObserver: ObservableObject {
    @Published var height: CGFloat = 0
    private var cancellables = Set<AnyCancellable>()

    init() {
        // sink with a weak capture: assign(to:on:) would retain this
        // observer through its own cancellables and leak it.
        NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)
            .compactMap { $0.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect }
            .map { $0.height }
            .sink { [weak self] height in self?.height = height }
            .store(in: &cancellables)
        NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
            .map { _ in CGFloat(0) }
            .sink { [weak self] _ in self?.height = 0 }
            .store(in: &cancellables)
    }
}

// MARK: - Chat context

/// The page context the chat is aware of. Built from the store and the
/// current tab; passed into the panel so replies can reference it.
struct AskCadeContext {
    let pageName: String
    let displayName: String
    let todayPlanSummary: String
    let yesterdayLoadSummary: String
    let goalSummary: String
    let readinessSummary: String
}

// MARK: - Bubble

/// The floating Ask Cade bubble. Place it in a ZStack above the tab bar.
struct AskCadeBubble: View {
    @EnvironmentObject private var store: AppStore
    @Binding var isChatOpen: Bool

    var body: some View {
        if store.coachChatEnabled {
            Button(action: { isChatOpen = true }) {
                ZStack {
                    Circle()
                        .fill(Color.cadenceAccent)
                        .frame(width: store.isLiveWorkout ? 14 : 56, height: store.isLiveWorkout ? 14 : 56)
                    if !store.isLiveWorkout {
                        Image(systemName: "message.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .opacity(store.isLiveWorkout ? 0.5 : 1)
                .shadow(color: .black.opacity(0.2), radius: 6, x: 0, y: 3)
            }
            .frame(width: 56, height: 56)
            .accessibilityLabel(store.isLiveWorkout ? "Ask Cade (workout in progress)" : "Ask Cade")
        }
    }
}

// MARK: - Chat panel

struct AskCadeChatPanel: View {
    @EnvironmentObject private var store: AppStore
    let context: AskCadeContext
    @Binding var isOpen: Bool

    @State private var messages: [AskCadeMessage] = []
    @State private var draft = ""
    @StateObject private var keyboard = KeyboardHeightObserver()
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(messages) { message in
                            chatRow(message)
                        }
                    }
                    .padding()
                }
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
            inputRow
        }
        .frame(maxWidth: .infinity)
        .frame(height: 420)
        .background(Color(.systemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: -4)
        .padding(.horizontal, 12)
        // Only this panel pops above the keyboard; the shell stays put.
        .padding(.bottom, keyboard.height > 0 ? keyboard.height - 40 : 0)
        .animation(.easeOut(duration: 0.25), value: keyboard.height)
        .onAppear {
            if messages.isEmpty {
                messages.append(AskCadeMessage(role: .cade, text: greeting()))
            }
        }
    }

    private var header: some View {
        HStack {
            LogoBarsView(height: 22)
            VStack(alignment: .leading, spacing: 0) {
                Text("Cade")
                    .font(.system(size: 16, weight: .bold))
                Text("Your coach · \(context.pageName)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(action: { isOpen = false }) {
                Image(systemName: "xmark")
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Close chat")
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private func chatRow(_ message: AskCadeMessage) -> some View {
        HStack {
            if message.role == .user { Spacer(minLength: 40) }
            Text(message.text)
                .font(.system(size: 15))
                .padding(12)
                .background(message.role == .user ? Color.cadenceAccent : Color(.secondarySystemBackground))
                .foregroundStyle(message.role == .user ? .white : .primary)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            if message.role == .cade { Spacer(minLength: 40) }
        }
        .id(message.id)
    }

    private var inputRow: some View {
        HStack(spacing: 8) {
            TextField("Ask Cade…", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.send)
                .onSubmit(send)
            Button("Send", action: send)
                .buttonStyle(.borderedProminent)
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        messages.append(AskCadeMessage(role: .user, text: text))
        draft = ""
        let answer = Self.reply(for: text, context: context, store: store)
        // Small delay so the reply reads as a response, not an echo.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            messages.append(AskCadeMessage(role: .cade, text: answer))
        }
    }

    private func greeting() -> String {
        var parts: [String] = []
        if !context.displayName.isEmpty {
            parts.append("Hi \(context.displayName).")
        } else {
            parts.append("Hi.")
        }
        parts.append(context.todayPlanSummary)
        if !context.readinessSummary.isEmpty {
            parts.append(context.readinessSummary)
        }
        parts.append("What would you like to know?")
        return parts.joined(separator: " ")
    }

    /// PROTOTYPE reply engine. Answers from the page context and the stored
    /// plan with short, honest lines, and says plainly when there is not
    /// enough data. A live Cade conversational engine replaces this method;
    /// nothing here pretends to be it.
    static func reply(for text: String, context: AskCadeContext, store: AppStore) -> String {
        let lower = text.lowercased()
        if lower.contains("today") {
            return "\(context.todayPlanSummary) \(context.readinessSummary)".trimmingCharacters(in: .whitespaces)
        }
        if lower.contains("yesterday") || lower.contains("last week") {
            return context.yesterdayLoadSummary.isEmpty
                ? "Nothing logged yesterday yet, so there is nothing to review."
                : context.yesterdayLoadSummary
        }
        if lower.contains("goal") {
            return context.goalSummary.isEmpty
                ? "No goal set yet — set one in Settings → My plan."
                : context.goalSummary
        }
        if lower.contains("tired") || lower.contains("sore") || lower.contains("hard") {
            return "If today feels hard, tap Easier on the Coach tab and Cade will ease the session — one change, with the reason shown."
        }
        return "I can talk through today's plan, yesterday's load, and your goals. Ask about one of those and I will keep it short."
    }
}

struct AskCadeMessage: Identifiable {
    enum Role { case cade, user }
    let id = UUID()
    let role: Role
    let text: String
}
