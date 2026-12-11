import Testing
import Foundation
@testable import Deep

/// The teacher layer is additive on the wire and in the playlist cache: content
/// from an older server, or cached by an earlier build, carries neither
/// `teacherId` nor `teachers` and must still decode, as a collection with no
/// teacher layer.
@MainActor
struct SoundTeacherDecodingTests {
  private static func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
  }

  // MARK: - The cached model

  @Test("A cached collection without teachers decodes with no teacher layer")
  func cachedCollectionWithoutTeachers() throws {
    let collection = try Self.decode(SoundCollection.self, """
      {"id":"c1","title":"Roots","subtitle":"Steady","palette":"aurora",
       "tracks":[{"id":"t1","title":"Arriving","duration":320}]}
      """)
    #expect(collection.teachers.isEmpty)
    #expect(collection.tracks[0].teacherId == nil)
    #expect(collection.teacher(for: collection.tracks[0]) == nil)
  }

  @Test("A cached collection with teachers keeps them and resolves each track's")
  func cachedCollectionWithTeachers() throws {
    let collection = try Self.decode(SoundCollection.self, """
      {"id":"c1","title":"Roots","subtitle":"Steady","palette":"aurora",
       "tracks":[
         {"id":"t1","title":"Arriving","duration":320,"teacherId":"m"},
         {"id":"t2","title":"Naming","duration":436,"teacherId":"n"},
         {"id":"t3","title":"Staying","duration":484,"teacherId":"m"},
         {"id":"t4","title":"Untaught","duration":200}
       ],
       "teachers":[
         {"id":"m","name":"V. Michael","bio":"Plain English","imageURL":"https://example.com/m.jpg"},
         {"id":"n","name":"V. Nick"}
       ]}
      """)
    #expect(collection.teachers.map(\.name) == ["V. Michael", "V. Nick"])
    #expect(collection.teachers[0].imageURL == URL(string: "https://example.com/m.jpg"))
    #expect(collection.teachers[1].bio == nil)
    #expect(collection.teachers[1].imageURL == nil)
    #expect(collection.teacher(for: collection.tracks[1])?.name == "V. Nick")
    #expect(collection.teacher(for: collection.tracks[3]) == nil)
    #expect(collection.tracks(by: collection.teachers[0]).map(\.id) == ["t1", "t3"])
  }

  @Test("Encoding and decoding again keeps the teacher layer (the playlist cache)")
  func roundTrip() throws {
    let original = SoundLibrary.deepTeacher[0]
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(SoundCollection.self, from: data)
    #expect(decoded == original)
    #expect(!decoded.teachers.isEmpty)
    #expect(decoded.tracks.contains { $0.teacherId != nil })
  }

  // MARK: - The wire

  private static let wireTrack = """
    "durationSeconds":320,"kind":"GUIDED","audioUrl":null,"isPremium":false,"displayOrder":0
    """

  @Test("A collection from an older server, without teachers, maps with no teacher layer")
  func wireWithoutTeachers() throws {
    let dto = try Self.decode(CollectionDTO.self, """
      {"id":"c1","categoryId":"k","title":"Roots","subtitle":"Steady","palette":"aurora",
       "imageUrl":null,"isPremium":false,"displayOrder":0,
       "tracks":[{"id":"t1","title":"Arriving",\(Self.wireTrack)}]}
      """)
    let collection = APISoundContentRepository.collection(from: dto)
    #expect(collection.teachers.isEmpty)
    #expect(collection.tracks[0].teacherId == nil)
  }

  @Test("A collection with teachers maps their names, bios, portraits and track links")
  func wireWithTeachers() throws {
    let dto = try Self.decode(CollectionDTO.self, """
      {"id":"c1","categoryId":"k","title":"Roots","subtitle":"Steady","palette":"aurora",
       "imageUrl":null,"isPremium":false,"displayOrder":0,
       "tracks":[
         {"id":"t1","title":"Arriving","teacherId":"m",\(Self.wireTrack)},
         {"id":"t2","title":"Naming","teacherId":null,\(Self.wireTrack)}
       ],
       "teachers":[
         {"id":"m","name":"V. Michael","bio":"Plain English","imageUrl":"http://localhost:8080/m.jpg"},
         {"id":"n","name":"V. Nick","bio":null,"imageUrl":null}
       ]}
      """)
    let collection = APISoundContentRepository.collection(from: dto)
    #expect(collection.teachers.map(\.id) == ["m", "n"])
    #expect(collection.teachers[0].bio == "Plain English")
    #expect(collection.teachers[0].imageURL == URL(string: "http://localhost:8080/m.jpg"))
    #expect(collection.teachers[1].imageURL == nil)
    #expect(collection.tracks.map(\.teacherId) == ["m", nil])
  }
}
