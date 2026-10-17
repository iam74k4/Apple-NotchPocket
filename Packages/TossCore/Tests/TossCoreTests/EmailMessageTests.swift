import Foundation
import Testing
@testable import TossCore

/// Mail から引いた .eml を読む。日本語の文字コード、MIME の入れ子、引用の落とし方。
struct EmailMessageTests {
    /// ヘッダと本文（バイト）から .eml を作る。改行は CRLF（Mail の書き出しと同じ）
    func eml(_ headers: [String], _ body: Data) -> Data {
        var d = Data((headers.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        d.append(body)
        return d
    }
    func b64(_ s: String, _ encoding: String.Encoding) -> String { s.data(using: encoding)!.base64EncodedString() }

    @Test func japaneseISO2022JP() throws {
        let subject = "=?ISO-2022-JP?B?\(b64("見積の件", .iso2022JP))?="
        let name = "=?ISO-2022-JP?B?\(b64("山田 太郎", .iso2022JP))?="
        let body = "山田です。見積の期限、金曜まで延ばせますか？\r\nよろしくお願いします。".data(using: .iso2022JP)!
        let data = eml(["From: \(name) <taro@example.jp>", "Subject: \(subject)", "Date: Fri, 16 Oct 2026 10:00:00 +0900",
                        "MIME-Version: 1.0", "Content-Type: text/plain; charset=ISO-2022-JP", "Content-Transfer-Encoding: 7bit"], body)
        let m = try #require(EmailMessage.parse(data))
        #expect(m.subject == "見積の件")
        #expect(m.fromName == "山田 太郎")
        #expect(m.fromAddress == "taro@example.jp")
        #expect(m.body.contains("見積の期限、金曜まで延ばせますか？"))
        #expect(m.date != nil)
    }

    @Test func shiftJISEightBit() throws {
        let body = "佐藤です。①の資料を送ってください。".data(using: .shiftJIS)!
        let data = eml(["From: sato@example.jp", "Subject: =?Shift_JIS?B?\(b64("資料の件", .shiftJIS))?=",
                        "Content-Type: text/plain; charset=Shift_JIS", "Content-Transfer-Encoding: 8bit"], body)
        let m = try #require(EmailMessage.parse(data))
        #expect(m.subject == "資料の件")
        #expect(m.body.contains("資料を送ってください"))
        #expect(m.fromName == nil && m.fromAddress == "sato@example.jp")
    }

    @Test func quotedPrintableUTF8() throws {
        let qp = "Hi,=0D=0Acould you send the updated quote by Friday? Thanks =E2=80=94 Mark=\r\ns."
        let data = eml(["From: Mark Lee <mark@acme.com>", "Subject: Updated quote",
                        "Content-Type: text/plain; charset=utf-8", "Content-Transfer-Encoding: quoted-printable"], Data(qp.utf8))
        let m = try #require(EmailMessage.parse(data))
        #expect(m.body.contains("could you send the updated quote by Friday?"))
        #expect(m.body.contains("Thanks — Mark"), "=E2=80=94 は全角ダッシュ")
        #expect(m.body.contains("Marks."), "行末の = は折り返し")
        #expect(m.fromName == "Mark Lee")
    }

    @Test func htmlOnlyAlternative() throws {
        let html = "<html><head><style>p{color:red}</style></head><body><p>Hello&nbsp;Taro,</p><p>Can we meet <b>Thursday</b> at 3?<br>Thanks</p><script>alert(1)</script></body></html>"
        let body = """
        --XYZ\r
        Content-Type: text/html; charset=utf-8\r
        Content-Transfer-Encoding: base64\r
        \r
        \(Data(html.utf8).base64EncodedString(options: .lineLength76Characters))\r
        --XYZ--\r

        """
        let data = eml(["From: a@b.com", "Subject: Meet", "Content-Type: multipart/alternative; boundary=\"XYZ\""], Data(body.utf8))
        let m = try #require(EmailMessage.parse(data))
        #expect(m.body.contains("Hello Taro,"))
        #expect(m.body.contains("Can we meet Thursday at 3?"))
        #expect(!m.body.contains("alert") && !m.body.contains("color:red") && !m.body.contains("<"))
    }

    @Test func nestedMixedWithAttachmentPrefersPlain() throws {
        let body = """
        preamble\r
        --OUTER\r
        Content-Type: multipart/alternative; boundary="INNER"\r
        \r
        --INNER\r
        Content-Type: text/plain; charset=utf-8\r
        \r
        プレーンの本文です。\r
        --INNER\r
        Content-Type: text/html; charset=utf-8\r
        \r
        <p>HTML の本文です。</p>\r
        --INNER--\r
        --OUTER\r
        Content-Type: application/pdf; name="invoice.pdf"\r
        Content-Disposition: attachment; filename="invoice.pdf"\r
        Content-Transfer-Encoding: base64\r
        \r
        JVBERi0xLjQKJcfsj6IK\r
        --OUTER--\r

        """
        let data = eml(["From: \"鈴木\" <suzuki@example.jp>", "Subject: 請求書", "Content-Type: multipart/mixed; boundary=OUTER"], Data(body.utf8))
        let m = try #require(EmailMessage.parse(data))
        #expect(m.body == "プレーンの本文です。")
        #expect(m.fromName == "鈴木")
    }

    @Test func foldedHeadersAndAdjacentEncodedWords() throws {
        let first = "=?UTF-8?B?\(b64("来週の", .utf8))?="
        let second = "=?UTF-8?B?\(b64("打ち合わせ", .utf8))?="
        let data = eml(["From: =?UTF-8?Q?=E7=94=B0=E4=B8=AD?= <tanaka@example.jp>", "Subject: \(first)", " \(second)",
                        "Reply-To: team@example.jp", "Message-ID: <abc@example.jp>"], Data("本文".utf8))
        let m = try #require(EmailMessage.parse(data))
        #expect(m.subject == "来週の打ち合わせ", "折り返しと、並んだ符号化語の間の空白を消す")
        #expect(m.fromName == "田中")
        #expect(m.replyTo == "team@example.jp")
        #expect(m.replyAddress == "team@example.jp", "Reply-To があればそちらへ返す")
        #expect(m.messageID == "abc@example.jp")
    }

    @Test func addressForms() {
        #expect(EmailMessage.parseAddress("\"山田 太郎\" <taro@example.jp>").name == "山田 太郎")
        #expect(EmailMessage.parseAddress("Taro <taro@example.jp>").address == "taro@example.jp")
        #expect(EmailMessage.parseAddress("taro@example.jp (Taro)").name == "Taro")
        #expect(EmailMessage.parseAddress("taro@example.jp").address == "taro@example.jp")
        #expect(EmailMessage.parseAddress("undisclosed-recipients:;").address == nil)
    }

    @Test func stripsQuotedHistory() throws {
        let english = """
        Sure, Thursday works.\r
        \r
        On Thu, Oct 15, 2026 at 9:00 AM Mark <mark@acme.com> wrote:\r
        > Does Thursday work?\r
        > Thanks\r

        """
        let m = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: Re: Meet"], Data(english.utf8))))
        #expect(m.body == "Sure, Thursday works.")

        let japanese = """
        承知しました。\r
        > 前のメール\r
        よろしくお願いします。\r
        \r
        2026年10月16日(金) 10:00 山田 太郎 <taro@example.jp>:\r
        前の本文\r

        """
        let j = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: Re: 見積"], Data(japanese.utf8))))
        #expect(j.body == "承知しました。\nよろしくお願いします。")

        let outlook = "了解です。\r\n\r\n-----Original Message-----\r\nFrom: x\r\n"
        let o = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: Re"], Data(outlook.utf8))))
        #expect(o.body == "了解です。")
    }

    @Test func dates() {
        #expect(EmailMessage.parseDate("Fri, 16 Oct 2026 10:00:00 +0900") != nil)
        #expect(EmailMessage.parseDate("16 Oct 2026 10:00:00 +0900 (JST)") != nil)
        #expect(EmailMessage.parseDate("tomorrow") == nil)
    }

    @Test func notAnEmail() {
        #expect(EmailMessage.parse(Data("just some text without headers".utf8)) == nil)
        #expect(EmailMessage.parse(Data("Hello world\r\n\r\nbody".utf8)) == nil, "ヘッダの形でない")
        #expect(EmailMessage.parse(Data("X-Foo: bar\r\n\r\nbody".utf8)) == nil, "差出人も件名も日付も無い")
        #expect(EmailMessage.parse(Data()) == nil)
    }

    @Test func longBodyIsCut() throws {
        let long = String(repeating: "あ", count: 20_000)
        let m = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: long", "Content-Type: text/plain; charset=utf-8"], Data(long.utf8))))
        #expect(m.body.count == EmailMessage.bodyLimit)
    }

    @Test func becomesAMailItem() throws {
        let m = EmailMessage(fromName: "山田 太郎", fromAddress: "taro@example.jp", replyTo: nil, subject: "見積の件",
                             body: "山田です。見積の期限、金曜まで延ばせますか？")
        let item = try #require(Item.mail(m))
        #expect(item.kind == .text)
        #expect(item.title == "見積の件")
        #expect(item.text?.hasPrefix("From: 山田 太郎\nSubject: 見積の件\n\n山田です。") == true)
        #expect(item.mail == Item.MailInfo(name: "山田 太郎", address: "taro@example.jp", subject: "見積の件"))
        let dated = try #require(Item.mail(EmailMessage(fromAddress: "a@b.jp", subject: "x", date: Date(timeIntervalSince1970: 1_792_000_000), messageID: "id@b.jp", body: "本文")))
        #expect(dated.mail?.date == Date(timeIntervalSince1970: 1_792_000_000) && dated.mail?.messageID == "id@b.jp", "相対の期限は送った日から数える")
        let noReply = try #require(Item.mail(EmailMessage(subject: "お知らせ", body: "本文")))
        #expect(noReply.mail == nil, "宛先が無ければ返信はできない")
        #expect(Item.mail(EmailMessage(body: "  ")) == nil)
    }

    // MARK: 見直しで見つかった物

    /// ISO-2022-JP の中の Windows の拡張（NEC の特殊文字 ㈱ ①）。手で作ったバイト（ESC $ B 2D6A = ㈱、2D21 = ①）
    @Test func iso2022jpWithNECCharacters() throws {
        var body = "山田です。見積をお願いします。".data(using: .iso2022JP)!
        body.append(Data("\r\n".utf8))
        body.append(Data([0x1B, 0x24, 0x42, 0x2D, 0x6A, 0x3B, 0x33, 0x45, 0x44, 0x1B, 0x28, 0x42]))   // ㈱山田
        body.append(Data(" ".utf8))
        body.append(Data([0x1B, 0x24, 0x42, 0x2D, 0x21, 0x1B, 0x28, 0x42]))   // ①
        let subjectBytes = Data([0x1B, 0x24, 0x42, 0x2D, 0x6A, 0x1B, 0x28, 0x42]) + "見積".data(using: .iso2022JP)!
        let data = eml(["From: a@b.jp", "Subject: =?ISO-2022-JP?B?\(subjectBytes.base64EncodedString())?=",
                        "Content-Type: text/plain; charset=ISO-2022-JP"], body)
        let m = try #require(EmailMessage.parse(data))
        #expect(m.body.contains("山田です。見積をお願いします。"), "1 文字のせいで本文ごと化けない")
        #expect(m.body.contains("㈱山田"))
        #expect(m.body.contains("①"))
        #expect(!m.body.contains("\u{1B}"))
        #expect(m.subject == "㈱見積")
    }

    @Test func encodedWordSplitMidCharacter() throws {
        let bytes = Array("見積の件について".utf8)
        let a = Data(bytes[0..<4]).base64EncodedString(), b = Data(bytes[4...]).base64EncodedString()
        let m = try #require(EmailMessage.parse(eml(["From: a@b.jp", "Subject: =?UTF-8?B?\(a)?=", " =?UTF-8?B?\(b)?="], Data("x".utf8))))
        #expect(m.subject == "見積の件について")
    }

    @Test func outlookForwardKeepsTheRequest() throws {
        let noComment = "________________________________\r\nFrom: Client <c@x.com>\r\nSent: Thursday, October 15, 2026 9:00 AM\r\nTo: Boss\r\nSubject: Quote\r\n\r\nPlease send the quote by Friday.\r\n"
        let m = try #require(EmailMessage.parse(eml(["From: Boss <b@x.com>", "Subject: FW: Quote"], Data(noComment.utf8))))
        #expect(m.body == "Please send the quote by Friday.", "コメント無しの転送は中身を残し、見出しの行だけ落とす")
        let withComment = "Please handle this.\r\n\r\n" + noComment
        let c = try #require(EmailMessage.parse(eml(["From: Boss <b@x.com>", "Subject: FW: Quote"], Data(withComment.utf8))))
        #expect(c.body.contains("Please handle this.") && c.body.contains("Please send the quote by Friday."), "転送の件名なら転送した中身も残す")
        #expect(!c.body.contains("Sent:"))
    }

    @Test func forwardedAsAttachment() throws {
        let inner = "From: Client <c@x.com>\r\nSubject: Quote\r\nContent-Type: text/plain\r\n\r\nPlease send the quote by Friday.\r\n"
        let body = "--O\r\nContent-Type: text/plain\r\n\r\nFYI\r\n--O\r\nContent-Type: message/rfc822\r\nContent-Disposition: attachment\r\n\r\n\(inner)--O--\r\n"
        let m = try #require(EmailMessage.parse(eml(["From: b@x.com", "Subject: Fwd: Quote", "Content-Type: multipart/mixed; boundary=O"], Data(body.utf8))))
        #expect(m.body.contains("FYI"))
        #expect(m.body.contains("Please send the quote by Friday."), "添付で転送されたメールの本文も読む")
    }

    @Test func wrappedAttributionsAndHeaderBlocks() throws {
        let gmail = "Thanks, that works for me.\r\n\r\nOn Thu, Oct 15, 2026 at 9:00 AM Mark Lee <mark.lee@acmecorporation.com>\r\nwrote:\r\n> Does Thursday work?\r\n"
        let g = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: Re: Meet"], Data(gmail.utf8))))
        #expect(g.body == "Thanks, that works for me.", "折り返した見出しの日時を期限にしない")
        let outlook = "承知しました。\r\n\r\n差出人: 山田 太郎 <taro@example.jp>\r\n送信日時: 2026年10月16日 10:00\r\n宛先: 自分\r\n件名: 見積\r\n\r\n前の本文\r\n"
        let o = try #require(EmailMessage.parse(eml(["From: a@b.jp", "Subject: RE: 見積"], Data(outlook.utf8))))
        #expect(o.body == "承知しました。")
    }

    @Test func quoteHeadersDoNotCutRealContent() throws {
        let text = "On Monday I wrote: the plan is fine.\r\n________________________________\r\nNext steps are below.\r\nPlease review by Friday.\r\n"
        let m = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: Plan"], Data(text.utf8))))
        #expect(m.body.contains("On Monday I wrote: the plan is fine."))
        #expect(m.body.contains("Please review by Friday."), "見出しの続かない区切り線では切らない")
    }

    @Test func mixedKeepsTextAfterInlineImage() throws {
        let body = "--M\r\nContent-Type: text/plain\r\n\r\nPart one.\r\n--M\r\nContent-Type: image/png\r\nContent-Transfer-Encoding: base64\r\n\r\niVBORw0KGgo=\r\n--M\r\nContent-Type: text/plain\r\n\r\nPart two.\r\n--M--\r\n"
        let m = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: x", "Content-Type: multipart/mixed; boundary=M"], Data(body.utf8))))
        #expect(m.body.contains("Part one.") && m.body.contains("Part two."))
    }

    @Test func entitiesDecodeOnce() {
        #expect(EmailMessage.decodeEntities("&amp;lt;b&amp;gt; &#x3042;&#12354; &hellip; &Amp;") == "&lt;b&gt; ああ … &")
        #expect(EmailMessage.decodeEntities("&unknown; & x") == "&unknown; & x")
    }

    @Test func formatFlowed() throws {
        let body = "This is a long line that was \r\nwrapped by the client.\r\nNew line.\r\n"
        let m = try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: x", "Content-Type: text/plain; charset=utf-8; format=flowed"], Data(body.utf8))))
        #expect(m.body.hasPrefix("This is a long line that was wrapped by the client.\nNew line."))
    }

    @Test func multipleReplyTo() throws {
        let m = try #require(EmailMessage.parse(eml(["From: \"Lee, Mark\" <mark@acme.com>", "Subject: x", "Reply-To: a@acme.com, \"Billing, Team\" <billing@acme.com>"], Data("x".utf8))))
        #expect(m.fromName == "Lee, Mark", "引用符の中のカンマで分けない")
        #expect(m.replyTo == "a@acme.com, billing@acme.com")
    }

    @Test func oddBoundaries() throws {
        let padded = "--B  \r\nContent-Type: text/plain\r\n\r\nPadded boundary works.\r\n--B--  \r\n"
        #expect(try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: x", "Content-Type: multipart/mixed; boundary=B"], Data(padded.utf8)))).body == "Padded boundary works.")
        let open = "--B\r\nContent-Type: text/plain\r\n\r\nNo closing boundary.\r\n"
        #expect(try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: x", "Content-Type: multipart/mixed; boundary=B"], Data(open.utf8)))).body == "No closing boundary.")
        let regex = "--a.b*c+?\r\nContent-Type: text/plain\r\n\r\nRegex characters.\r\n--a.b*c+?--\r\n"
        #expect(try #require(EmailMessage.parse(eml(["From: a@b.com", "Subject: x", "Content-Type: multipart/mixed; boundary=\"a.b*c+?\""], Data(regex.utf8)))).body == "Regex characters.")
    }

    @Test func deepNestingStops() {
        var body = "x"
        for i in 0..<20 { body = "--b\(i)\r\nContent-Type: multipart/mixed; boundary=b\(i + 1)\r\n\r\n\(body)\r\n--b\(i)--\r\n" }
        let data = eml(["From: a@b.com", "Subject: deep", "Content-Type: multipart/mixed; boundary=b0"], Data(body.utf8))
        #expect(EmailMessage.parse(data)?.subject == "deep", "深すぎる入れ子でも止まらずに返す")
    }
}
