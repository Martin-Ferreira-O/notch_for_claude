import XCTest
@testable import NotchForClaude

final class ClaudeWatcherTests: XCTestCase {

    // Fixture: dos líneas con timestamp + una assistant con el shape real de `usage`.
    private let transcriptFixture = """
    {"type":"user","timestamp":"2026-06-30T01:27:39.526Z","message":{"role":"user"}}
    {"type":"assistant","timestamp":"2026-06-30T01:28:00.000Z","message":{"model":"claude-opus-4-8","usage":{"input_tokens":2,"cache_creation_input_tokens":7047,"cache_read_input_tokens":36406,"output_tokens":431}}}
    """

    func testTranscriptParsesModelAndContextUsed() {
        let p = Transcript.parse(transcriptFixture)
        XCTAssertEqual(p?.model, "claude-opus-4-8")
        // contextUsed = input + cache_creation + cache_read = 2 + 7047 + 36406
        XCTAssertEqual(p?.contextUsed, 43_455)
        XCTAssertNotNil(p?.startTime, "debe tomar el primer timestamp como inicio")
    }

    func testTranscriptTakesLastAssistant() {
        let two = transcriptFixture + "\n" + """
        {"type":"assistant","timestamp":"2026-06-30T01:29:00.000Z","message":{"model":"claude-sonnet-4-6","usage":{"input_tokens":10,"cache_creation_input_tokens":0,"cache_read_input_tokens":90}}}
        """
        let p = Transcript.parse(two)
        XCTAssertEqual(p?.model, "claude-sonnet-4-6")
        XCTAssertEqual(p?.contextUsed, 100)
    }

    func testTranscriptIgnoresNonAssistantTail() {
        let withTail = transcriptFixture + "\n" + #"{"type":"user","timestamp":"2026-06-30T01:30:00.000Z","message":{"role":"user"}}"#
        XCTAssertEqual(Transcript.parse(withTail)?.model, "claude-opus-4-8")
    }

    func testTranscriptParsesWholeSecondTimestamp() {
        // Timestamp sin fracción de segundo: runtime no debe quedarse en 0.
        let line = #"{"type":"assistant","timestamp":"2026-06-30T01:28:00Z","message":{"model":"claude-opus-4-8","usage":{"input_tokens":1,"cache_creation_input_tokens":0,"cache_read_input_tokens":0}}}"#
        XCTAssertNotNil(Transcript.parse(line)?.startTime)
    }

    func testTaskParseMapsStatus() {
        let data = #"{"id":"2","subject":"Configurar base de datos","activeForm":"Configurando Postgres","status":"in_progress","blocks":[],"blockedBy":[]}"#.data(using: .utf8)!
        let t = Tasks.parse(data)
        XCTAssertEqual(t?.id, "2")
        XCTAssertEqual(t?.subject, "Configurar base de datos")
        XCTAssertEqual(t?.activeForm, "Configurando Postgres")
        XCTAssertEqual(t?.status, .inProgress)
        XCTAssertEqual(t?.status.label, "En curso")
    }

    func testTaskParseRejectsUnknownStatus() {
        let data = #"{"id":"1","subject":"x","activeForm":"y","status":"bogus"}"#.data(using: .utf8)!
        XCTAssertNil(Tasks.parse(data))
    }

    func testSessionTasksDirNames() {
        // El transcript se llama <sessionId>.jsonl y sus tareas viven en session-<primeros8>/
        // (verificado: session-67644b0c ↔ 67644b0c-….jsonl), con fallback al uuid completo (formato viejo).
        let id = "5f9b3245-4c1e-442c-9b69-fe960d6188e6"
        XCTAssertEqual(sessionTasksDirNames(for: id), ["session-5f9b3245", id])
    }

    func testContextWindowDefault() {
        XCTAssertEqual(contextWindow(for: "claude-opus-4-8"), 200_000)
        XCTAssertEqual(contextWindow(for: "modelo-desconocido"), 200_000)
    }

    func testStateProgressAndFraction() {
        let s = ClaudeState()
        s.contextUsed = 50_000
        s.contextWindow = 200_000
        s.tasks = [
            TaskItem(id: "1", subject: "a", activeForm: "", status: .completed),
            TaskItem(id: "2", subject: "b", activeForm: "", status: .inProgress),
            TaskItem(id: "3", subject: "c", activeForm: "", status: .pending),
            TaskItem(id: "4", subject: "d", activeForm: "", status: .completed),
        ]
        XCTAssertEqual(s.completed, 2)
        XCTAssertEqual(s.total, 4)
        XCTAssertEqual(s.progress, 0.5, accuracy: 0.0001)
        XCTAssertEqual(s.contextFraction, 0.25, accuracy: 0.0001)
        XCTAssertEqual(s.currentTask?.id, "2", "currentTask = primera en curso")
    }

    func testRuntimeFormat() {
        XCTAssertEqual(formatRuntime(372), "6:12")     // m:ss
        XCTAssertEqual(formatRuntime(3_725), "1:02")   // h:mm
        XCTAssertEqual(formatTokens(156_547), "156.5k")  // 1A: una decimal
    }
}
