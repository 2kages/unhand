import Foundation
import Testing
@testable import PhoneCore

@Test func keepsEveryConversationApart() throws {
    let place = URL.temporaryDirectory.appending(path: "phonecore-history-\(UUID())")
    defer { try? FileManager.default.removeItem(at: place) }
    let history = History(place: place), start = Date()
    let add = { (session: String, isLasting: Bool, minutes: Double, picture: Data?) in
        let from = JSON(["client": "ChatGPT", "session": session, "lasting": isLasting])
        let call = History.call("phone_read", JSON(["why": "look"]), did: "Read the screen", took: .milliseconds(12), error: false, text: "a\nb")
        try history.add(from, at: start + minutes * 60, call, picture: picture)
    }
    try add("one", true, 0, Data(repeating: 1, count: 100))
    try add("two", false, 1, Data(repeating: 2, count: 100))
    try add("one", true, 2, nil)
    try add("two", false, 3, nil)
    #expect(History.listed(place).count == 2)
    // An hour later it is the same conversation only for a client that names it.
    try add("one", true, 100, nil)
    #expect(History.listed(place).count == 2)
    try add("two", false, 100, nil)
    let all = History.listed(place)
    #expect(all.count == 3)

    let lines = try String(contentsOf: all[0].appending(path: History.calls), encoding: .utf8).split(separator: "\n").map { try JSON(reading: Data($0.utf8)) }
    #expect(lines.count == 3)
    #expect(lines[0]["client"].string == "ChatGPT" && lines[0]["text"].string == "a\nb" && lines[0]["args"]["why"].string == "look" && lines[0]["ms"].uint == 12 && lines[0]["error"].bool == false)
    #expect(abs(lines[0]["at"].double! - start.timeIntervalSince1970) < 0.001)
    #expect(FileManager.default.fileExists(atPath: all[0].appending(path: lines[0]["picture"].string!).path))

    // Too little room: the older picture goes, all lines stay.
    try history.makeRoom(150)
    #expect(History.listed(all[0]).count == 1 && History.listed(all[1]).count == 2)
}
