import Foundation
import Testing
@testable import PhoneCore

@Test func readsNumbersAsTheyAre() throws {
    let a = try JSON(reading: Data(#"{"whole":3,"half":1.5,"yes":true,"below":-1,"text":"3","nothing":null}"#.utf8))
    #expect(a["whole"].uint == 3 && a["whole"].double == 3 && a["whole"].bool == nil)
    #expect(a["half"].uint == nil && a["half"].double == 1.5)
    #expect(a["yes"].bool == true && a["yes"].uint == nil && a["yes"].double == nil)
    #expect(a["below"].uint == nil && a["text"].uint == nil && a["nothing"].string == nil && a["none"]["deeper"].string == nil)
}

@Test func takesTextApartByItsSigns() {
    #expect(" a\u{a0}\n b ".cleaned == "a b" && " a b\u{3000}".trimmed == "a b" && " \n".trimmed == "")
    #expect("e\u{301}x".prefix(scalars: 1) == "e")
    #expect("\u{e9}" == "e\u{301}" && !"\u{e9}".same("e\u{301}"))
    #expect("Zalo".has("al") && "Zalo".has("") && !"Zalo".has("Zalo!") && "e\u{301}".has("e"))
}
