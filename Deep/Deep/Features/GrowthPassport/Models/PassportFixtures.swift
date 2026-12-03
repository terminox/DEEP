#if DEBUG
import Foundation

/// They follow the seeded catalog (oak 0/200/700, sakura 0/150/400/900, lotus
/// 0/250/650) so they read like the real thing. Art URLs point nowhere real;
/// `FixtureImageLoader` paints them as gradients.
extension GrowthPassport {
  static let firstWeek = GrowthPassport(
    language: .english,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "Mali Srisuk", memberSince: day("2026-11-26")),
    plants: [
      oak(sunlight: 14, reached: [day("2026-11-26")]),
    ],
    practice: PassportPractice(sessions: 5, minutes: 38, practiceDays: 4, firstSessionOn: day("2026-11-26")),
    pause: PassportPause(attended: 1, firstOn: day("2026-11-29")),
    compassion: [
      PassportCause(causeID: "peace", label: "Peace & Well-being", hearts: 6, firstGivenOn: day("2026-11-29")),
    ],
    peaceMessages: PassportPeaceMessages(count: 0, firstOn: nil)
  )

  static let sixMonths = GrowthPassport(
    language: .english,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "Mali Srisuk", memberSince: day("2026-04-12")),
    plants: [
      oak(sunlight: 412, reached: [day("2026-04-12"), day("2026-07-03")]),
    ],
    practice: PassportPractice(sessions: 96, minutes: 812, practiceDays: 71, firstSessionOn: day("2026-04-12")),
    pause: PassportPause(attended: 23, firstOn: day("2026-04-15")),
    compassion: [
      PassportCause(causeID: "peace", label: "Peace & Well-being", hearts: 40, firstGivenOn: day("2026-04-15")),
      PassportCause(causeID: "education", label: "Education", hearts: 32, firstGivenOn: day("2026-06-02")),
      PassportCause(causeID: "nature", label: "Nature", hearts: 18, firstGivenOn: day("2026-08-22")),
    ],
    peaceMessages: PassportPeaceMessages(count: 2, firstOn: day("2026-05-10"))
  )

  static let sixMonthsThai = GrowthPassport(
    language: .thai,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "มะลิ ศรีสุข", memberSince: day("2026-04-12")),
    plants: [
      PassportPlant(
        id: "oak",
        name: "ต้นโอ๊ก",
        tagline: "มั่นคงและแข็งแรง",
        palette: .mist,
        isSelected: true,
        sunlight: 412,
        nextThreshold: 700,
        stages: [
          stage(0, "ต้นกล้าโอ๊ก", 0, .reached(on: day("2026-04-12")), art: "oak-0"),
          stage(1, "โอ๊กหนุ่ม", 200, .reached(on: day("2026-07-03")), art: "oak-1"),
          stage(2, "โอ๊กเต็มวัย", 700, .ahead, art: "oak-2"),
        ]
      ),
    ],
    practice: PassportPractice(sessions: 96, minutes: 812, practiceDays: 71, firstSessionOn: day("2026-04-12")),
    pause: PassportPause(attended: 23, firstOn: day("2026-04-15")),
    compassion: [
      PassportCause(causeID: "peace", label: "สันติภาพและความเป็นอยู่ที่ดี", hearts: 40, firstGivenOn: day("2026-04-15")),
      PassportCause(causeID: "education", label: "การศึกษา", hearts: 32, firstGivenOn: day("2026-06-02")),
      PassportCause(causeID: "nature", label: "ธรรมชาติ", hearts: 18, firstGivenOn: day("2026-08-22")),
    ],
    peaceMessages: PassportPeaceMessages(count: 2, firstOn: day("2026-05-10"))
  )

  static let twoYears = GrowthPassport(
    language: .english,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "Mali Srisuk", memberSince: day("2024-11-02")),
    plants: [
      oak(sunlight: 1286, reached: [day("2024-11-02"), day("2025-02-14"), day("2025-09-30")]),
      sakura(sunlight: 640, reach: [
        .reached(on: day("2025-10-04")),
        .reached(on: day("2025-12-20")),
        .reached(on: nil),
        .ahead,
      ]),
      PassportPlant(
        id: "lotus",
        name: "Lotus",
        tagline: "Calm & Mindful",
        palette: .veil,
        isSelected: false,
        sunlight: 120,
        nextThreshold: 250,
        stages: [
          stage(0, "Seed", 0, .reached(on: day("2026-03-01")), art: "lotus-0"),
          stage(1, "Rising Stem", 250, .ahead, art: "lotus-1"),
          stage(2, "Open Lotus", 650, .ahead, art: "lotus-2"),
        ]
      ),
    ],
    practice: PassportPractice(sessions: 412, minutes: 3960, practiceDays: 318, firstSessionOn: day("2024-11-02")),
    pause: PassportPause(attended: 141, firstOn: day("2024-11-06")),
    compassion: [
      PassportCause(causeID: "peace", label: "Peace & Well-being", hearts: 168, firstGivenOn: day("2024-11-06")),
      PassportCause(causeID: "education", label: "Education", hearts: 131, firstGivenOn: day("2025-01-09")),
      PassportCause(causeID: "healthcare", label: "Healthcare", hearts: 74, firstGivenOn: day("2025-03-01")),
      PassportCause(causeID: "nature", label: "Nature", hearts: 92, firstGivenOn: day("2025-06-05")),
      PassportCause(causeID: "community", label: "Community", hearts: 55, firstGivenOn: day("2026-02-20")),
      PassportCause(causeID: "lanterns", label: "Other causes", hearts: 12, firstGivenOn: day("2026-06-11")),
    ],
    peaceMessages: PassportPeaceMessages(count: 9, firstOn: day("2025-01-22"))
  )

  static let newcomer = GrowthPassport(
    language: .english,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "Mali Srisuk", memberSince: day("2026-12-03")),
    plants: [
      oak(sunlight: 0, reached: [nil]),
    ],
    practice: PassportPractice(sessions: 0, minutes: 0, practiceDays: 0, firstSessionOn: nil),
    pause: PassportPause(attended: 0, firstOn: nil),
    compassion: [],
    peaceMessages: PassportPeaceMessages(count: 0, firstOn: nil)
  )

  static let unplanted = GrowthPassport(
    language: .english,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "Mali Srisuk", memberSince: day("2026-12-03")),
    plants: [],
    practice: PassportPractice(sessions: 0, minutes: 0, practiceDays: 0, firstSessionOn: nil),
    pause: PassportPause(attended: 0, firstOn: nil),
    compassion: [],
    peaceMessages: PassportPeaceMessages(count: 0, firstOn: nil)
  )

  static let crowded = GrowthPassport(
    language: .english,
    timeZone: "Asia/Bangkok",
    holder: PassportHolder(name: "Maliwan Srisuk-Wongsawat na Ayutthaya", memberSince: day("2023-01-15")),
    plants: (0..<5).map { number in
      PassportPlant(
        id: "plant-\(number)",
        name: ["Sakura", "Moonflower", "Jasmine", "Bamboo", "Wisteria"][number],
        tagline: "Gentle & Open",
        palette: [.bloom, .dusk, .dawn, .mist, .veil][number],
        isSelected: number == 0,
        sunlight: 1400,
        nextThreshold: nil,
        stages: (0..<4).map { index in
          stage(
            index,
            ["Bud", "Budding Branch", "Blossoming", "Full Bloom"][index],
            [0, 150, 400, 900][index],
            .reached(on: day(String(format: "202%ld-0%ld-1%ld", 3 + index / 2, number + 1, index))),
            art: "plant-\(number)-\(index)"
          )
        }
      )
    },
    practice: PassportPractice(sessions: 1204, minutes: 11_820, practiceDays: 902, firstSessionOn: day("2023-01-15")),
    pause: PassportPause(attended: 512, firstOn: day("2023-01-20")),
    compassion: twoYears.compassion,
    peaceMessages: PassportPeaceMessages(count: 38, firstOn: day("2023-02-02"))
  )

  // MARK: Builders

  private static func oak(sunlight: Int, reached: [CalendarDay?]) -> PassportPlant {
    let ladder = [("Seedling", 0), ("Young Oak", 200), ("Mature Oak", 700)]
    let next = ladder.dropFirst(reached.count).first?.1
    return PassportPlant(
      id: "oak",
      name: "Oak",
      tagline: "Steady & Strong",
      palette: .mist,
      isSelected: true,
      sunlight: sunlight,
      nextThreshold: next,
      stages: ladder.enumerated().map { index, entry in
        stage(
          index,
          entry.0,
          entry.1,
          index < reached.count ? .reached(on: reached[index]) : .ahead,
          art: "oak-\(index)"
        )
      }
    )
  }

  private static func sakura(sunlight: Int, reach: [PassportStage.Reach]) -> PassportPlant {
    let ladder = [("Bud", 0), ("Budding Branch", 150), ("Blossoming", 400), ("Full Bloom", 900)]
    let next = ladder.dropFirst(reach.filter { $0 != .ahead }.count).first?.1
    return PassportPlant(
      id: "sakura",
      name: "Sakura",
      tagline: "Gentle & Open",
      palette: .bloom,
      isSelected: false,
      sunlight: sunlight,
      nextThreshold: next,
      stages: ladder.enumerated().map { index, entry in
        stage(index, entry.0, entry.1, reach[index], art: "sakura-\(index)")
      }
    )
  }

  private static func stage(
    _ index: Int,
    _ name: String,
    _ threshold: Int,
    _ reach: PassportStage.Reach,
    art: String
  ) -> PassportStage {
    PassportStage(
      index: index,
      name: name,
      sunlightRequired: threshold,
      reach: reach,
      artURL: URL(string: "https://fixtures.deeppeace.space/garden/\(art).png")
    )
  }

  private static func day(_ string: String) -> CalendarDay {
    CalendarDay(string)!
  }
}

extension PassportIssueReference {
  static let sample = PassportIssueReference(
    code: "K7M2Q9XH4TAB",
    displayCode: "K7M2-Q9XH-4TAB",
    verifyURL: URL(string: "https://deeppeace.space/verify/K7M2-Q9XH-4TAB")!,
    issuedAt: Date(timeIntervalSince1970: 1_796_285_700)
  )
}

extension PassportIssue {
  static func sample(_ passport: GrowthPassport = .sixMonths) -> PassportIssue {
    PassportIssue(reference: .sample, passport: passport)
  }
}
#endif
