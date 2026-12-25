import AppKit
import NotchCore
import Observation
import SwiftUI

@MainActor @Observable final class BrainModel {
    private(set) var summary: BrainSummary?
    /// Nil until the first read finishes.
    private(set) var quotas: [QuotaReading]?

    /// Reads nothing while the module is switched off.
    func start(while enabled: @escaping @MainActor () -> Bool) {
        Task.detached(priority: .utility) { [weak self] in
            while true {
                guard let self else { return }
                if await enabled() { await self.apply(BrainSummary.read()) }
                try? await Task.sleep(for: .seconds(15))
            }
        }
        Task.detached(priority: .utility) { [weak self] in
            while true {
                guard let self else { return }
                if await enabled() { await self.apply(QuotaReader().read()) }
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }
    private func apply(_ next: BrainSummary?) { if next != summary { summary = next } }

    private func apply(_ next: [QuotaReading]) { if next != quotas { quotas = next } }

    func openControlCenter() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "me.dasoft.braincontrolcenter") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: .init())
    }
}

struct BrainCard: View {
    let brain: BrainModel

    var body: some View {
        Card {
            // Re-evaluated every 30 s so ages and stale marks move on even when the files do not change.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                let stale = brain.summary?.isStale(at: context.date) ?? true
                HStack(alignment: .top, spacing: 16) {
                    Group {
                        if let s = brain.summary { approvals(s) } else { missing(L("Awaiting approval")) }
                    }.opacity(stale ? 0.5 : 1)
                    quotas(now: context.date)
                    Group {
                        if let s = brain.summary { alfred(s, stale: stale) } else { missing("ALFRED") }
                    }.opacity(stale ? 0.5 : 1)
                }
            }
        }
        .contentShape(.rect)
        .onTapGesture { brain.openControlCenter() }
        .help(L("Open Control Center"))
    }

    private func column<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            content()
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func approvals(_ s: BrainSummary) -> some View {
        column(L("Awaiting approval")) {
            Text("\(s.approvals.count)").font(.system(size: 18, weight: .semibold)).monospacedDigit()
                .foregroundStyle(s.approvals.isEmpty ? Color.primary : .yellow)
            Text(s.approvals.first ?? L("Nothing waiting")).font(.system(size: 10)).foregroundStyle(.secondary)
                .help(s.approvals.joined(separator: "\n"))
            Text(L("\(s.blocked) blocked")).font(.system(size: 10)).foregroundStyle(.secondary)
        }
    }

    private func missing(_ title: String) -> some View {
        column(title) { Text(L("No data")).font(.system(size: 10)).foregroundStyle(.secondary) }
    }

    private func quotas(now: Date) -> some View {
        column(L("Quotas · last reading")) {
            ForEach(brain.quotas ?? []) { q in
                HStack(spacing: 4) {
                    Text("\(q.provider) · \(window(q.minutes))")
                    Spacer(minLength: 0)
                    if q.hasReset(at: now) {
                        Text(L("reset")).foregroundStyle(.secondary)
                    } else {
                        Text(percent(q.used / 100)).foregroundStyle(q.used >= 80 ? .orange : .primary)
                    }
                    Text(age(q.measured, now)).foregroundStyle(.secondary).frame(width: 54, alignment: .trailing)
                }
                .font(.system(size: 10)).monospacedDigit()
                .help(L("Read: \(q.measured.formatted(date: .abbreviated, time: .shortened))")
                      + (q.resets.map { "\n" + L("Resets: \($0.formatted(date: .abbreviated, time: .shortened))") } ?? ""))
            }
            if brain.quotas?.isEmpty ?? true { Text(brain.quotas == nil ? L("Reading…") : L("No records")).font(.system(size: 10)).foregroundStyle(.secondary) }
        }
    }

    private func alfred(_ s: BrainSummary, stale: Bool) -> some View {
        column("ALFRED") {
            HStack(spacing: 6) {
                Circle().fill(stale ? .gray : color(s.alfred)).frame(width: 7, height: 7)
                Text(["Running": L("Running"), "Stopped": L("Stopped"), "Degraded": L("Degraded"), "Unknown": L("Unknown")][s.alfred] ?? s.alfred)
                    .font(.system(size: 12, weight: .medium))
            }
            if let p = s.alfredPipeline {
                Text(p == "Idle" ? L("Idle") : p).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            if stale {
                Text(L("Data from \(s.generated.formatted(date: .omitted, time: .shortened))"))
                    .font(.system(size: 10)).foregroundStyle(.yellow)
            }
        }
    }

    private func color(_ status: String) -> Color {
        switch status { case "Running": .green; case "Degraded": .orange; default: .gray }
    }
    private func window(_ minutes: Int) -> String {
        minutes % 1440 == 0 ? L("\(minutes / 1440)-day") : L("\(minutes / 60)-hour")
    }
    private func age(_ date: Date, _ now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date) / 60))
        if minutes < 60 { return L("\(minutes)m ago") }
        return minutes < 1440 ? L("\(minutes / 60)h ago") : L("\(minutes / 1440)d ago")
    }
}
