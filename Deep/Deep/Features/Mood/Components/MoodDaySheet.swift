import SwiftUI

/// Keep it's title never changes: whether there is anything to keep is said
/// by its being enabled.
struct MoodDaySheet: View {
  /// The store's value for the day, live: the draft follows it if it moves
  /// while the sheet is open.
  let saved: MoodEntry?
  let keep: (MoodEntry) -> Void

  @State private var draft: MoodDraft
  /// What the field shows, held here rather than read through the draft so a
  /// paste past the limit is cut on screen too, not only in the model.
  @State private var text: String
  @State private var detent: PresentationDetent = Self.restingDetent
  @FocusState private var isWriting: Bool
  @Environment(\.dismiss) private var dismiss

  private static let restingDetent = PresentationDetent.height(436)

  init(day: MoodDay, isToday: Bool, saved: MoodEntry?, keep: @escaping (MoodEntry) -> Void) {
    let draft = MoodDraft(day: day, isToday: isToday, saved: saved)
    self.saved = saved
    self.keep = keep
    _draft = State(initialValue: draft)
    _text = State(initialValue: draft.text)
  }

  var body: some View {
    VStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          heading
          if let question {
            Text(question)
              .font(DeepType.body)
              .foregroundStyle(.driftGrey)
              .padding(.top, 24)
          }
          toneRow
            .padding(.top, question == nil ? 20 : 10)
          reflection
            .padding(.top, draft.phase == .reading ? 30 : 23)
        }
        .padding(.horizontal, .edge)
        .padding(.top, 24)
        .padding(.bottom, 10)
      }
      .scrollIndicators(.hidden)
      .scrollBounceBehavior(.basedOnSize)
      .scrollDismissesKeyboard(.interactively)

      keepButton
        .padding(.horizontal, .edge)
        .padding(.top, 12)
        .padding(.bottom, 6)
    }
    .animation(.exhale, value: draft.tone)
    .animation(.exhale, value: draft.phase)
    .animation(.exhale, value: draft.canKeep)
    .animation(.exhale, value: isWriting)
    .sensoryFeedback(.selection, trigger: draft.tone)
    .onChange(of: isWriting) { _, writing in
      if writing { detent = .large }
    }
    // After the update that inserted the field: focus asked for in the same
    // update as the insertion is often dropped.
    .onChange(of: draft.phase) { _, phase in
      if phase == .editing { isWriting = true }
    }
    .onChange(of: text) { _, typed in
      let capped = MoodNote.capped(typed)
      if capped != typed { text = capped }
      draft.write(capped)
    }
    .onChange(of: saved) { _, latest in
      draft.follow(saved: latest)
    }
    .presentationDetents([Self.restingDetent, .large], selection: $detent)
    .presentationDragIndicator(.visible)
    .presentationBackground { AtmosphereBackground() }
  }

  // MARK: - Heading

  private var heading: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(draft.isToday ? String(localized: "TODAY", bundle: .app, locale: .app) : draft.day.weekdayName.uppercased(with: .app))
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
      Text(draft.day.monthAndDay)
        .font(DeepType.displayTitle)
        .foregroundStyle(.deepPlum)
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }

  private var question: String? {
    switch draft.question {
    case .today: String(localized: "How is today?", bundle: .app, locale: .app)
    case .pastDay: String(localized: "How was this day?", bundle: .app, locale: .app)
    case nil: nil
    }
  }

  // MARK: - Tones

  private var toneRow: some View {
    HStack(spacing: 0) {
      ForEach(MoodTone.allCases, id: \.self) { tone in
        toneButton(tone)
      }
    }
  }

  private func toneButton(_ tone: MoodTone) -> some View {
    let isChosen = draft.tone == tone
    let isDimmed = draft.tone != nil && !isChosen
    return Button {
      draft.stage(tone)
    } label: {
      VStack(spacing: 3) {
        MoodToneOrb(tone: tone, diameter: 34, isRinged: isChosen)
          .opacity(isDimmed ? 0.45 : 1)
        Text(tone.name)
          .font(DeepType.micro.weight(isChosen ? .medium : .regular))
          .foregroundStyle(isChosen ? Color.deepPlum : Color.driftGrey)
          .lineLimit(1)
          .minimumScaleFactor(0.75)
      }
      .frame(maxWidth: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(.softPress)
    .accessibilityLabel(tone.name)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
  }

  // MARK: - Reflection

  private var reflection: some View {
    VStack(alignment: .leading, spacing: 0) {
      // The control rides over the eyebrow rather than beside it, so Edit and
      // Done coming and going never moves the words below.
      Text("YOUR REFLECTION")
        .font(DeepType.micro)
        .tracking(.microTracking)
        .foregroundStyle(.driftGrey)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .trailing) { reflectionControl }

      switch draft.phase {
      case .reading:
        Text(draft.text)
          .font(DeepType.body)
          .foregroundStyle(.deepPlum)
          .lineSpacing(1)
          .fixedSize(horizontal: false, vertical: true)
          .padding(20)
          .frame(maxWidth: .infinity, alignment: .leading)
          .frostedCard(cornerRadius: .tile)
          .padding(.top, 19)
          .transition(.opacity)
      case .editing:
        Text("How did you feel after your session?")
          .font(DeepType.sectionTitle)
          .foregroundStyle(.deepPlum)
          .opacity(draft.isWordsEnabled ? 1 : 0.55)
          .padding(.top, 6)
        wordsField
          .padding(.top, 11)
          .transition(.opacity)
      }
    }
  }

  @ViewBuilder
  private var reflectionControl: some View {
    if isWriting {
      Button { isWriting = false } label: { controlLabel("Done") }
        .buttonStyle(.softPress)
        .transition(.opacity)
    } else if draft.phase == .reading {
      Button { draft.beginEditing() } label: { controlLabel("Edit") }
        .buttonStyle(.softPress)
        .transition(.opacity)
    }
  }

  /// Caption-sized to look at, 44pt to hit: the padding that makes the target
  /// is taken back out of the layout so the row keeps its height.
  private func controlLabel(_ title: LocalizedStringKey) -> some View {
    Text(title)
      .font(DeepType.caption.weight(.semibold))
      .foregroundStyle(.deepPlum)
      .padding(.horizontal, 12)
      .padding(.vertical, 14)
      .contentShape(Rectangle())
      .padding(.horizontal, -12)
      .padding(.vertical, -14)
  }

  private var wordsField: some View {
    TextField(
      "Write a few words…",
      text: $text,
      axis: .vertical
    )
    .font(DeepType.body)
    .foregroundStyle(.deepPlum)
    .lineSpacing(1)
    .lineLimit(3...8)
    .focused($isWriting)
    .disabled(!draft.isWordsEnabled)
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .frostedCard(cornerRadius: .tile)
    .opacity(draft.isWordsEnabled ? 1 : 0.6)
  }

  // MARK: - Keep it

  private var keepButton: some View {
    Button {
      guard let entry = draft.entry else { return }
      isWriting = false
      keep(entry)
      dismiss()
    } label: {
      Text("Keep it")
        .font(DeepType.sectionTitle)
        .foregroundStyle(.white)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(
          Capsule().fill(LinearGradient(
            colors: [.lavenderMist, .blushPowder],
            startPoint: .leading, endPoint: .trailing
          ))
        )
        .shadow(color: .lavenderMist.opacity(draft.canKeep ? 0.4 : 0), radius: 12, x: 0, y: 6)
        .opacity(draft.canKeep ? 1 : 0.45)
    }
    .buttonStyle(.softPress)
    .disabled(!draft.canKeep)
  }
}

#if DEBUG
#Preview("Day sheet — today, nothing kept") {
  MoodDaySheetPreview(day: MoodDay(year: 2026, month: 10, day: 9)!, isToday: true, saved: nil)
}

#Preview("Day sheet — today, kept with words") {
  let day = MoodDay(year: 2026, month: 10, day: 9)!
  MoodDaySheetPreview(
    day: day,
    isToday: true,
    saved: MoodEntry(day: day, tone: .light, note: "walked home in the rain")
  )
}

#Preview("Day sheet — a past day") {
  MoodDaySheetPreview(day: MoodDay(year: 2026, month: 8, day: 10)!, isToday: false, saved: nil)
}

private struct MoodDaySheetPreview: View {
  let day: MoodDay
  let isToday: Bool
  let saved: MoodEntry?
  @State private var isPresented = true

  var body: some View {
    ZStack {
      AtmosphereBackground()
      Button { isPresented = true } label: { Text(verbatim: "Open") }
    }
    .sheet(isPresented: $isPresented) {
      MoodDaySheet(day: day, isToday: isToday, saved: saved) { _ in }
    }
  }
}
#endif
