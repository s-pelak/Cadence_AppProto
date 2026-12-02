// LearnView.swift
//
// Learn — the glossary + how-to science library. It lives in Settings,
// not in Athlete. It is pure general science — NOT how the app works.
// Explanations move INTO Learn and OUT of other screens.
//
// Contents: zones, training types, strength science, nutrition, diabetes
// and exercise, sleep/HRV, cardiac drift, adaptation, race priority —
// plus "The science check", which audits every coaching rule with an
// established / practice / heuristic verdict and its sources, including
// flagging the user's own requests when they are not backed by evidence.

import SwiftUI

struct LearnView: View {
    @State private var selectedArticle: LearnArticle? = nil
    @State private var showingScienceCheck = false

    var body: some View {
        List {
            Section {
                Button(action: { showingScienceCheck = true }) {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 16))
                            .foregroundStyle(Color.cadenceAccent)
                            .frame(width: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("The science check")
                                .font(.system(size: 16))
                            Text("Every coaching rule, audited — established, practice, or heuristic.")
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
            } header: {
                Text("Audit")
            }

            ForEach(LearnContent.groups, id: \.self) { group in
                Section(group) {
                    ForEach(LearnContent.articles.filter { $0.group == group }) { article in
                        Button(action: { selectedArticle = article }) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(article.title)
                                        .font(.system(size: 16))
                                        .foregroundStyle(.primary)
                                    Text(article.summary)
                                        .font(.system(size: 13))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Section {
                Text("Sources: Coggan (power / PMC), Foster (session-RPE load), Gabbett (acute:chronic workload ratio), Jeukendrup (endurance fueling), Battelino et al. (CGM / time in range), Morton et al. (protein).")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            } header: {
                Text("Sources")
            }
        }
        .navigationTitle("Learn")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedArticle) { article in
            NavigationStack {
                LearnArticleView(article: article)
            }
        }
        .sheet(isPresented: $showingScienceCheck) {
            NavigationStack {
                LearnScienceCheckView()
            }
        }
    }
}

// MARK: - Article detail

struct LearnArticleView: View {
    let article: LearnArticle
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(article.title)
                    .font(.cadenceDisplay(size: 28))
                Text(article.summary)
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                ForEach(Array(article.body.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph)
                        .font(.system(size: 15))
                }
                Color.clear.frame(height: 40)
            }
            .padding(CadenceLayout.screenPadding)
        }
        .navigationTitle("Learn")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }
}

// MARK: - Science check

struct LearnScienceCheckView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("The science check")
                    .font(.cadenceDisplay(size: 28))
                Text("Every coaching rule, audited against established principles. Anything vibed in rather than backed by evidence is flagged here — including the user's own requests.")
                    .font(.system(size: 15))
                    .foregroundStyle(.secondary)
                ForEach(LearnContent.scienceCheck) { entry in
                    CadenceCard {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(entry.rule)
                                    .font(.system(size: 15, weight: .semibold))
                                Spacer()
                                CadencePill(data: CadencePillData(entry.verdict.label, color: verdictColor(entry.verdict)))
                            }
                            Text(entry.source)
                                .font(.system(size: 13, weight: .medium))
                            Text(entry.detail)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Color.clear.frame(height: 40)
            }
            .padding(CadenceLayout.screenPadding)
        }
        .navigationTitle("Science check")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private func verdictColor(_ verdict: ScienceVerdict) -> Color {
        switch verdict {
        case .established: return .readinessHigh
        case .practice: return .readinessModerate
        case .heuristic: return .readinessLow
        case .flagged: return .red
        }
    }
}
