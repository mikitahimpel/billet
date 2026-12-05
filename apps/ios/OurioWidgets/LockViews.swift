import Design
import MoodInterface
import ProfileInterface
import WidgetInterface
import WidgetUI
import SwiftUI
import WidgetKit

// Lock Screen views: one glyph or two short lines, drawn for the system's vibrant tint, so no colour carries meaning.
// Shared with the app, which draws them live in Settings.

extension EnvironmentValues {
    /// The Settings gallery draws these views outside a widget, where the system gauge has no look of its own.
    @Entry var drawsGaugesItself = false
}

/// Where Lock Screen content sits inside the system's background: Apple's own rectangular widgets keep their words
/// this far from the rounded edge, and a circular one keeps its ring off the rim.
enum LockMetrics {
    static let rectangularInset = EdgeInsets(top: Space.xs, leading: Space.s, bottom: Space.xs, trailing: Space.s)
    static let lineSpacing = Space.xxs
    static let ringWidth = Space.xs
    /// The open part of the ring, at the bottom: the label sits in it, as on the system's circular gauge.
    static let ringGap = 0.25
}

extension View {
    /// A rectangular Lock Screen widget's lines: leading, centred top to bottom, clear of the rounded edge.
    func lockRectangular() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(LockMetrics.rectangularInset)
    }
}

/// A gauge drawn by hand: a ring with a label, or a bar, in the vibrant white of the Lock Screen.
struct DrawnRing<Label: View, Value: View>: View {
    let progress: Double
    let label: Label
    let value: Value

    init(progress: Double, @ViewBuilder label: () -> Label, @ViewBuilder value: () -> Value) {
        self.progress = progress
        self.label = label()
        self.value = value()
    }

    private var start: Double { LockMetrics.ringGap / 2 }
    private var span: Double { 1 - LockMetrics.ringGap }

    var body: some View {
        ZStack {
            ZStack {
                Circle().trim(from: start, to: start + span)
                    .stroke(
                        .primary.opacity(0.28),
                        style: StrokeStyle(lineWidth: LockMetrics.ringWidth, lineCap: .round))
                Circle().trim(from: start, to: start + span * min(max(progress, 0), 1))
                    .stroke(.primary, style: StrokeStyle(lineWidth: LockMetrics.ringWidth, lineCap: .round))
            }
            .rotationEffect(.degrees(90))
            value
                .font(.ourioValue)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .padding(.horizontal, Space.s)
            label
                .font(.ourioMicro)
                .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(LockMetrics.ringWidth / 2)
    }
}

struct DrawnBar: View {
    let progress: Double

    var body: some View {
        Capsule().fill(.primary.opacity(0.28)).frame(height: Space.xs)
            .overlay(alignment: .leading) {
                GeometryReader { geo in Capsule().fill(.primary).frame(width: max(Space.xs, geo.size.width * progress)) }
            }
    }
}

extension View {
    func lockGround() -> some View {
        containerBackground(for: .widget) { AccessoryWidgetBackground() }
    }
}

extension PartnerMood {
    /// A plain glyph for the Lock Screen, where the clay faces would turn into a flat blob.
    var lockSymbol: String {
        switch self {
        case .happy: "face.smiling"
        case .sleepy: "moon.zzz.fill"
        case .missing: "heart.fill"
        case .busy: "book.fill"
        }
    }
}

extension MochiPose {
    var lockSymbol: String {
        switch self {
        case .purring: "heart.fill"
        case .asleep: "moon.zzz.fill"
        case .hungry: "fork.knife"
        case .drowsy: "zzz"
        case .cuddly: "hand.raised.fill"
        case .playful: "tennisball.fill"
        case .waiting: "envelope.fill"
        case .chirpy: "music.note"
        case .napping: "zzz"
        case .quiet: "ellipsis.bubble.fill"
        case .idle: "pawprint.fill"
        }
    }
}

// MARK: - Us

struct UsLockView: View {
    let entry: FamilyEntry
    let family: WidgetFamily
    private var s: OurioSnapshot { entry.snapshot }

    var body: some View {
        switch family {
        case .accessoryInline:
            if let days = s.daysTogether {
                ViewThatFits {
                    if let next = s.next {
                        Label("\(days) days · \(next.daysLeft == 0 ? "today" : "\(next.daysLeft)d to go")",
                              systemImage: "heart.fill")
                    }
                    Label("\(days) days together", systemImage: "heart.fill")
                    Label("\(days) days", systemImage: "heart.fill")
                }
            } else {
                Label(Couple.waitingLine, systemImage: "heart")
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: LockMetrics.lineSpacing) {
                Label(s.daysTogether.map { "Day \($0)" } ?? "Waiting", systemImage: s.daysTogether == nil ? "heart" : "heart.fill")
                    .font(.ourioHeadline)
                    .widgetAccentable()
                if let next = s.next {
                    Text(next.title).font(.ourioCaption).lineLimit(1)
                    Text(next.daysLeft == 0 ? "Today" : "in \(next.daysLeft) \(next.daysLeft == 1 ? "day" : "days")")
                        .font(.ourioCaption).foregroundStyle(.secondary)
                } else {
                    Text(s.daysTogether == nil ? "for your partner" : "together")
                        .font(.ourioCaption).foregroundStyle(.secondary)
                }
            }
            .lockRectangular()
        default:
            VStack(spacing: 0) {
                if let days = s.daysTogether {
                    Image(systemName: "heart.fill").font(.ourioMicro)
                    Text("\(days)").font(.ourioTitle).monospacedDigit().minimumScaleFactor(0.5).widgetAccentable()
                    Text("days").font(.ourioMicro)
                } else {
                    Image(systemName: "heart").font(.ourioTitle).widgetAccentable()
                        .accessibilityLabel(Couple.waitingLine)
                }
            }
        }
    }
}

// MARK: - Streak

struct StreakLockView: View {
    let entry: FamilyEntry
    let family: WidgetFamily
    @Environment(\.drawsGaugesItself) private var drawsGauges
    private var glance: StreakGlance { StreakGlance(entry.facts.streak, on: entry.snapshot.date) }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label("Streak \(glance.count) · \(glance.caption)", systemImage: "flame.fill")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: LockMetrics.lineSpacing) {
                Label(glance.count > 0 ? "Streak \(glance.count)" : "No streak", systemImage: "flame.fill")
                    .font(.ourioHeadline)
                    .widgetAccentable()
                Text(glance.caption).font(.ourioCaption).foregroundStyle(.secondary).lineLimit(1)
                Group {
                    if drawsGauges {
                        DrawnBar(progress: glance.progress)
                    } else {
                        Gauge(value: glance.progress) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                    }
                }
                .padding(.top, LockMetrics.lineSpacing)
            }
            .lockRectangular()
        default:
            if drawsGauges {
                DrawnRing(progress: glance.progress) { Image(systemName: "flame.fill") } value: {
                    Text("\(glance.count)").monospacedDigit()
                }
                .widgetAccentable()
            } else {
                Gauge(value: glance.progress) {
                    Image(systemName: "flame.fill")
                } currentValueLabel: {
                    Text("\(glance.count)").monospacedDigit()
                }
                .gaugeStyle(.accessoryCircular)
                .widgetAccentable()
            }
        }
    }
}

// MARK: - Mochi

struct CatLockView: View {
    let entry: FamilyEntry
    let family: WidgetFamily
    private var s: OurioSnapshot { entry.snapshot }
    private var pose: MochiPose { entry.pose }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label("\(s.catName) · \(pose.word)", systemImage: pose.lockSymbol)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: LockMetrics.lineSpacing) {
                Label("\(s.catName) · \(pose.word)", systemImage: pose.lockSymbol)
                    .font(.ourioHeadline)
                    .widgetAccentable()
                    .lineLimit(1)
                Text(pose.speech(s, drawing: entry.facts.drawing)).font(.ourioCaption).foregroundStyle(.secondary).lineLimit(2)
            }
            .lockRectangular()
        default:
            // One tap does what she needs: a meal when she is hungry, a pet otherwise.
            let symbol = Image(systemName: pose.lockSymbol).font(.ourioTitle).widgetAccentable()
            Group {
                if pose.care == .feed {
                    Button(intent: FeedMochiIntent()) { symbol }
                } else {
                    Button(intent: PetMochiIntent()) { symbol }
                }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityLabel("\(s.catName), \(pose.word.lowercased())")
        }
    }
}

// MARK: - Partner

struct PartnerLockView: View {
    let entry: FamilyEntry
    let family: WidgetFamily
    private var s: OurioSnapshot { entry.snapshot }
    private var news: PartnerNews? { PartnerNews.latest(s, drawing: entry.facts.drawing) }

    private var symbol: String {
        switch news {
        case .drawing: "scribble.variable"
        case .mood(let check): check.mood.lockSymbol
        case nil: "ellipsis"
        }
    }

    private var words: String {
        switch news {
        case .drawing: "drew you something"
        case .mood(let check): check.mood.title
        case nil: "Nothing yet"
        }
    }

    var body: some View {
        switch family {
        case .accessoryInline:
            Label("\(s.partner) · \(words)", systemImage: symbol).privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: LockMetrics.lineSpacing) {
                Label(s.partner, systemImage: symbol).font(.ourioHeadline).widgetAccentable()
                Text(words).font(.ourioCaption).lineLimit(1)
                if let news {
                    Text(news.sentLabel(relativeTo: s.date)).font(.ourioCaption).foregroundStyle(.secondary)
                }
            }
            .lockRectangular()
            .privacySensitive()
        default:
            Image(systemName: symbol)
                .font(.ourioTitle)
                .widgetAccentable()
                .privacySensitive()
                .accessibilityLabel("\(s.partner), \(words)")
        }
    }
}
