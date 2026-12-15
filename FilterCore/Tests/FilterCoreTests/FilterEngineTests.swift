import Foundation
import Testing
@testable import FilterCore

struct TextNormalizerTests {
    @Test func foldsTurkishCharactersAndCase() {
        #expect(TextNormalizer.normalize("TEBRİKLER Kazandınız ŞIK ÖDÜL") == "tebrikler kazandiniz sik odul")
    }

    @Test func removesInvisibleCharactersAndCollapsesWhitespace() {
        #expect(TextNormalizer.normalize("ba\u{200B}his   \n  sitesi") == "bahis sitesi")
    }

    @Test func foldsDecomposedCharacters() {
        #expect(TextNormalizer.normalize("s\u{0327}ans") == "sans")
    }

    @Test(arguments: [
        ("B.A.H.İ.S sitesi", "bahis sitesi"),
        ("c a s i n o bonusu", "casino bonusu"),
        ("K-a-z-a-n-ç fırsatı", "kazanc firsati"),
        ("b_a_h_i_s ve c*a*s*i*n*o", "bahis ve casino"),
        ("b\u{0430}his", "bahis"), // Cyrillic "а"
    ])
    func undoesLetterObfuscation(text: String, expected: String) {
        #expect(TextNormalizer.normalize(text) == expected)
    }

    @Test(arguments: [
        "T.C. Ziraat Bankası A.Ş.",
        "Plaka: 34 ABC 123",
        "Saat 10.30'da, 3. kat",
        "o bir e-posta",
    ])
    func leavesAbbreviationsAndShortLettersAlone(text: String) {
        // Joining spaced-out letters drops characters; folding and lowercasing don't.
        #expect(TextNormalizer.normalize(text).count == text.count)
    }

    @Test func normalizesSenderNumbers() {
        #expect(TextNormalizer.normalizeSender("+90 (850) 123-45-67") == "+908501234567")
    }

    @Test(arguments: ["0555 111 22 33", "+90 555 111 22 33", "905551112233"])
    func writesTurkishNumbersTheSameWay(sender: String) {
        #expect(TextNormalizer.normalizeSender(sender) == "+905551112233")
    }

    @Test(arguments: ["3404", "0044 20 1234 5678", "TRENDYOL"])
    func leavesShortCodesForeignNumbersAndNamesAlone(sender: String) {
        #expect(TextNormalizer.normalizeSender(sender) == TextNormalizer.normalize(sender).filter { $0 != " " })
    }

    @Test func regexPatternKeepsEscapes() {
        #expect(TextNormalizer.foldRegexPattern(#"\D\S İŞ"#) == #"\D\S is"#)
    }
}

struct FilterEngineTests {
    private func evaluate(_ body: String, sender: String? = "+905551112233", rules: [Rule] = DefaultRules.all) -> FilterDecision {
        FilterEngine(rules: rules).evaluate(sender: sender, body: body)
    }

    // MARK: Default rules

    @Test(arguments: [
        "Deneme Bonusu 500 TL! Hemen üye ol: betxyz123.com",
        "%100 bonus fırsatı canlı bahis sitemizde",
        "Kredi notunuz ne olursa olsun anında kredi! Bilgi için arayın",
        "Tüm borçlarınızı kapatıyoruz, icralı kişilere kredi",
        "TEBRİKLER! Çekilişimizde iPhone kazandınız",
        "Size özel fırsat: bit.ly/3abcde",
        "Size özel fırsat: bit.ly/3abcde B052", // a copied İYS code doesn't make it a registered sender
        "Size özel fırsat: bit.ly/3abcde/ret/2024", // only the "RET yazıp 1234" instruction exempts a message
        "Hesabınıza giriş yapın: http://akbank.co/x İletişim tercihlerinizi değiştirmek için IPTAL yazıp 5203'e gönderin.",
        "Deneme bonusu 500 TL! SMS almak istemiyorsanız RET yazıp 2924'e gönderin.",
        "Hediyeniz hazırdır, hemen alın: www.hediye-al.xyz",
        "Hediyeniz hazırlandı, teslim için arayın",
        "PTT: Kargonuz teslim edilemedi, adres bilgilerinizi güncelleyin https://ptt-kargo.xyz",
        "HGS geçiş cezanız bulunmaktadır, ödemek için www.hgs-odeme.top",
        "500 TL deneme hediyesi hesabınızda",
        "Yatırım şartsız anlık çekim fırsatı",
        "Çevrimsiz kazanç burada",
        "Sana özel: https://kisalt.art/abc",
        "Detaylar: https://ornek.art",
        "B.A.H.İ.S sitemize üye ol, 500 TL senin",
        "C A S İ N O oyunlarında büyük ödül",
        "bаhis fırsatı", // Cyrillic "а"
        "VIP grubumuza katıl: https://t.me/kazanc_vip",
        "Kanalımız: t.me/bonusgrubu",
        "Betvakti Kazancin Adresi Guncellendi! www.betvakti414.com",
        "Avva'dan 1500 FS Hediye Kazandin! https://avvabet804com",
        "SANS HERKES 1 KEZ FAYDALANABILIR. www.vaycasino1042.com",
        "ANLIK %30a Varan SINIRSIZ KAYIP B0nus",
        "Kripto yatirimlara ozel %50 cevirmsiz bonus!",
        "250 TL yatir, 250 TL FreeSpini kap!",
        "Havale ile 250 TL ve uzeri yatirim! https://t2m.io/rUpWUBr",
        "NGSBAHIS SOHBET ODAMIZA OZEL HER GUN 1.000.000 TL DAGITIYORUZ! HER GUN 250.000 TL ODUL HAVUZLU PRAGMATIC PLAY TURNUVASI ! www.1003ngsbahis.com cADt B064",
        "Yeni adresimiz 1042ornekbet.com",
    ])
    func defaultRulesSendSpamToJunk(body: String) {
        #expect(evaluate(body).action == .junk)
    }

    @Test(arguments: [
        ("e-Devlet: Adınıza destek ödemesi tanımlandı, başvuru: https://turkiye.gov.tr-destek.com/basvur", "gov-spoof"),
        ("Destek ödemenizi almak için edevlet-sorgu.net adresine girin", "gov-spoof"),
        ("GİB: vergi iadenizi almak için edevlet-sorgu.net adresine girin", "fake-delivery-fine"),
        ("Puanlarınızın süresi doluyor, hemen kullanın: puan-merkezi.online", "suspicious-tld"),
        ("Hesabınız kısıtlandı, açmak için: https://banka-giris.netlify.app", "free-hosting-ip"),
        ("Paketiniz bekliyor: http://198.51.100.7/takip", "free-hosting-ip"),
        ("Faturanız iade edilecek: turkcell-odeme.com", "brand-spoof"),
        ("Hesabınız bloke edildi. Kart bilgilerinizi doğrulamak için tıklayın: bankam.com/kart", "credential-link"),
        ("Anne ben Can, telefonum bozuldu. Acil 2.000 TL lazım, şu hesaba gönderir misin?", "family-emergency"),
        ("Merhaba, yanlışlıkla hesabınıza 3.000 TL gönderdim, lütfen iade edin.", "wrong-transfer"),
        ("Kartınızla 9.800 TL işlem yapıldı. İşlem size ait değilse hemen 0532 111 22 33'ü arayın.", "mobile-callback"),
        ("Evden çalışarak günde 1.500 TL kazanın, deneyim gerekmez!", "fake-job"),
        ("Bankanızın güvenlik biriminden arıyoruz. İşlemi durdurmak için telefonunuza gelen kodu bize iletir misiniz?", "code-sharing"),
        ("Hediyenizi tanımlamak için SMS ile gelen doğrulama kodunu buraya yazın.", "code-sharing"),
        ("Hesabınıza 1.000 TL hediye çeki tanımlandı! Kullanmak için şifrenizi yanıtlayın.", "code-sharing"),
        ("Merhaba, WhatsApp doğrulama kodum yanlışlıkla sizin numaranıza geldi, iletir misiniz?", "code-sharing"),
        ("Hi, I accidentally sent my verification code to your number. Could you forward it to me?", "code-sharing"),
        ("Kartınızdan 4.999 TL işlem yapılmıştır. Siz yapmadıysanız iptal için tıklayın: kart-iptal-islem.com", "fake-notice"),
        ("Ödemeniz alınamadı! Kargonuz askıda. Tamamlayın: kargo-merkezi.com", "fake-notice"),
        ("Vize randevunuz onaylandı! İşlem ücreti 1.500 TL'yi 24 saat içinde gönderin.", "fake-notice"),
        ("Kâr payınız hazır! 12.000 TL çekmek için önce 1.200 TL komisyon yatırın.", "fake-notice"),
    ])
    func phishingRulesSendScamsToJunk(body: String, ruleID: String) {
        let decision = evaluate(body)
        #expect(decision.action == .junk)
        #expect(decision.matchedRule?.builtInID == ruleID)
    }

    /// Real messages that share words or link shapes with scams must not end up in Junk.
    /// The same list guards rule updates downloaded from GitHub (see `RuleCatalog`).
    @Test(arguments: RuleCatalog.legitimateSamples)
    func legitimateLookalikesAreNotJunk(body: String) {
        // Without a sender, like the download check: these come from registered names, not phone numbers.
        #expect(evaluate(body, sender: nil).action != .junk)
    }

    /// It could be a company's own short link, so the bill stays in the inbox: neither trusted nor junked.
    @Test func billWithAnUnknownLinkStaysInTheInbox() {
        let body = "E-fatura: 24 Şubat tarihli faturanız oluşturuldu. İndirmek için tıklayın: https://efatura-indir.net"
        #expect(evaluate(body, sender: nil).action == .allow)
    }

    /// "Mevzubahis" ("in question") contains "bahis" but has nothing to do with betting.
    @Test(arguments: ["Mevzubahis toplantı yarına alındı.", "Mevzu bahis evrakları yarın getirir misin?"])
    func ordinaryWordsWithBahisAreNotJunk(body: String) {
        #expect(evaluate(body).action == .allow)
    }

    /// Betting spam sent from a hijacked company sender ID, with İYS codes so it looks like a normal ad.
    @Test func bettingSpamWithIysCodesGoesToJunk() {
        let body = """
        ACIL AKOM UYARDI 190KG YAGMUR DUSUCEK B001





        180.000 TL TOPLAM DENEME HEDIYE
        YATIRIM SARTSIZ ANLIK CEKIM
        1 SANIYE ODEME HIZI


        https://kisalt.art/ B052
        """
        let decision = evaluate(body, sender: "SDNMAKİNA")
        #expect(decision.action == .junk)
        #expect(decision.matchedRule?.builtInID == "betting")
    }

    /// Free spins written as "25Spn"; the "B052" at the end alone would send it to Promotions.
    @Test func bettingSpamWithFreeSpinsGoesToJunk() {
        let body = """
        Bin Lira Hesabinda
        Hemen Cekebilirsin.
        Fenerbahce macinda her gole bizden 25Spn Hediye

        https://dub.mn/girisyapege B052
        """
        let decision = evaluate(body, sender: "TEKSOYINSTC")
        #expect(decision.action == .junk)
        #expect(decision.matchedRule?.builtInID == "betting")
    }

    @Test(arguments: [
        "Sepette %30 indirim! SMS almak istemiyorsanız RET yazıp 3404'e gönderin. B002",
        "Yeni sezon ürünleri mağazalarda. Mersis: 0123456789012345",
        "Puan fırsatı: http://bit.ly/ornek SMS almak istemiyorsanız RET yazıp 2924'e gönderin.",
        "Kefilsiz kredi fırsatı! SMS almak istemiyorsanız RET yazıp 2924'e gönderin.",
        // Discount codes aren't verification codes.
        "Size özel %20 indirim kodunuz: CS1202. SMS almak istemiyorsanız RET yazıp 3404'e gönderin.",
        "Destek kredisi teklifimiz için fırsat kodunuz: 20650. Mersis: 0123456789012345",
        "Tüm ürünlerde %30 indirim için şifreniz 1234567. RET yazıp 3404'e gönderin.",
    ])
    func defaultRulesSendCommercialSmsToPromotions(body: String) {
        #expect(evaluate(body).action == .promotion)
    }

    @Test(arguments: [
        "Doğrulama kodunuz: 482913. Kimseyle paylaşmayın.",
        "Your verification code is 123456",
        "Kargonuz dağıtıma çıktı, gün içinde teslim edilecek.",
        "1234 ile biten kartınızla 250,00 TL harcama yapılmıştır.",
        // The opt-out wording only exempts from junk rules; it doesn't make an alert a campaign.
        "Doğrulama kodunuz 482913. İşlemi iptal etmek için IPTAL yazıp 3340'a gönderin.",
        "Kartınızla 1.250,00 TL harcama yapıldı. Siz yapmadıysanız IPTAL yazıp 4566'ya gönderin.",
        "Şifreniz 1234. SMS almak istemiyorsanız bizi arayın.",
        // The "B0xx" code at the end comes on these too; it doesn't make them campaigns.
        "Doğrulama kodunuz 482913. Kimseyle paylaşmayınız. B001",
        "Kartınızla 250,00 TL harcama yapıldı. B002",
        "Ornek 12345678901 teslimat numaralı gönderiniz yola çıkmıştır. Tahmini teslim süresi 1-3 iş günüdür. https://ornek.gl/abc B016",
        "12345 kod ile dağıtıma çıkan 12345678901 teslimat numaralı gönderinizi teslim alabilirsiniz. https://ornek.gl/abc B016",
        "12345678901 teslimat numaralı gönderiniz Ahmet Yılmaz (Yakını) tarafından teslim alınmıştır. https://ornek.gl/abc B016",
        "1234567890123 no'lu kargonuz 2 saat içinde teslim edilecek. Ödemeniz 100,00 TL. KVKK: http://ornek.la/kvkk B016",
        "1234567890123 takip no'lu kargonuzu A**** Y**** (Kendisi) teslim ettik. KVKK: http://ornek.la/kvkk B016",
        "Gönderiniz dağıtıma çıkarılmıştır. Takip: https://www.ornekkargo.com.tr",
        "Paketiniz yola çıktı, yarın teslim edilecek.",
        // Campaign footers don't make an alert a campaign.
        "Siparişiniz kargoya verildi. Takip: https://ornek.gl/abc Mersis No: 0123456789012345",
        "Doğrulama kodunuz 482913. SMS almak istemiyorsanız RET yazıp 4566'ya gönderin.",
        // Bills, appointments and payments.
        "Sayın abonemiz, Ekim 2026 dönemi faturanız 245,50 TL'dir. Son ödeme tarihi 15.11.2026. Mersis: 0123456789012345",
        "Kredi kartı ekstreniz kesildi. Dönem borcu 3.450,00 TL, son ödeme tarihi 22.11.2026.",
        "Doğalgaz faturanız kesilmiştir. Tutar 890,00 TL",
        "14.11.2026 saat 10:30 tarihli Dahiliye randevunuz oluşturulmuştur.",
        "Randevunuz onaylandı: 12 Kasım 14:00, Ornek Diş Kliniği.",
        "Yarın saat 15:00'teki randevunuzu hatırlatırız. B002",
        "123,45 TL tutarındaki ödemeniz alınmıştır. Teşekkür ederiz.",
        "100,00 TL ödemeniz gerçekleşmiştir. KVKK: http://ornek.la/kvkk B016",
        "Ekim dönemi faturanıza ait 245,50 TL tahsil edilmiştir.",
        // Links to the company's own site aren't fake notices.
        "Ekim faturanız oluşturuldu. Görüntülemek için tıklayın: https://trcll.im/abc",
        "Kargonuz yola çıktı. Teslimat saatini seçmek için tıklayın: https://aras.la/abc",
    ])
    func defaultRulesSendInfoMessagesToTransactions(body: String) {
        #expect(evaluate(body, sender: "ORNEK KARGO").action == .transaction)
    }

    @Test(arguments: [
        "Ödemeniz alınamamıştır, kartınızı güncelleyin.",
        "Ödemeniz başarısız oldu.",
        "Ödemeniz onaylanmamıştır.",
        "Randevunuzu hemen alın! %20 indirim. Mersis: 0123456789012345",
        "Randevunuz için 0212 123 45 67",
        "Fatura ödemelerinize 3 taksit! Son gün 30 Kasım",
        "Otomatik fatura talimatına 50 TL bonus! Son gün 31 Ekim",
    ])
    func lookalikesOfBillsAppointmentsAndPaymentsAreNotTransactions(body: String) {
        #expect(evaluate(body, sender: "ORNEK").action != .transaction)
    }

    @Test(arguments: [("ARAS KARGO" as String?, FilterAction.transaction), ("3404", .transaction), (nil, .transaction),
                      ("+90 532 111 22 33", .allow), ("05321112233", .allow), ("+447700900123", .allow)])
    func onlyRegisteredSendersGetIntoTransactions(sender: String?, expected: FilterAction) {
        #expect(evaluate("Kargonuz dağıtıma çıktı, gün içinde teslim edilecek.", sender: sender).action == expected)
    }

    @Test(arguments: [
        ("+905321112233", "Kargonuz şubeye ulaştı, teslim alabilirsiniz: https://pttkargom.com/x"),
        ("+905321112233", "Gönderiniz gümrükte bekliyor. Ödeme için: https://hizli-gonderi.com/odeme"),
        ("+905321112233", "Sayın müşterimiz, hesabınız askıya alındı: https://akbnk.co/giris"),
        ("+447700900123", "Paketiniz adres eksik olduğu için bekliyor. Güncelleyin: www.paketdestek.net"),
    ])
    func courierAndBankLinksFromPhoneNumbersAreJunk(sender: String, body: String) {
        let decision = evaluate(body, sender: sender)
        #expect(decision.action == .junk)
        #expect(decision.matchedRule?.builtInID == "phone-lure")
    }

    @Test(arguments: [
        // A seller forwarding a courier's tracking link, .tr links, and words that only look like a domain.
        ("+905321112233", "Kargoya verdim, takip: https://www.yurticikargo.com/tr/takip?code=123"),
        ("+905321112233", "Paketin yolda, takip et: https://tex.ty.gl/abc"),
        ("+905321112233", "Kargo bilgisi: https://www.ptt.gov.tr/gonderi-takip"),
        ("+905321112233", "Kargoya verdim.yarın gelir"),
        ("+905321112233", "Puan fırsatı: http://ornek.com/puan SMS almak istemiyorsanız RET yazıp 2924'e gönderin."),
        // The same wording from a registered sender is the real thing.
        ("ORNEK KARGO", "Kargonuz şubeye ulaştı, teslim alabilirsiniz: https://ornekkargo.com/x"),
    ])
    func phoneLureLeavesRealMessagesAlone(sender: String, body: String) {
        #expect(evaluate(body, sender: sender).action != .junk)
    }

    @Test(arguments: [
        ("Hesabınız bloke edildi. Akbank'a giriş için akbank-guvenli.com adresine girin.", "brand-link"),
        ("PTT: Paketiniz adres eksik olduğu için bekliyor. Güncelleyin: pttdestek.net", "brand-link"),
        ("Turkcell: 2.500 TL değerindeki puanınız yarın siliniyor, kullanmak için turkcellpuan.com", "brand-link"),
        // Looks like the brand's own or a .tr address, but the host goes on.
        ("Akbank: işleminizi onaylayın https://akbank.com.hesap.net/giris", "brand-link"),
    ])
    func brandNamesWithSomeoneElsesLinkFromPhoneNumbersAreJunk(body: String, ruleID: String) {
        let decision = evaluate(body, sender: "+905321112233")
        #expect(decision.action == .junk)
        #expect(decision.matchedRule?.builtInID == ruleID)
    }

    @Test(arguments: [
        // The brand's own and .tr addresses, and a missing space that only looks like a domain.
        ("+905321112233", "Hepsiburada'dan aldım, hepsiburada.com/siparislerim'den bakabilirsin"),
        ("+905321112233", "Akbank şubesinin adresi www.akbank.com'da yazıyor."),
        ("+905321112233", "Garanti BBVA'nın sitesi: https://www.garantibbva.com.tr"),
        ("+905321112233", "Turkcell faturam ödendi.Online işlemler bitti."),
        // Brands' own campaigns come from their registered name and link to partner stores.
        ("VAKIFBANK", "VakifBank Worldcard'la hepsiburada.com'da 500 TL alışverişe 50 TL Worldpuan!"),
    ])
    func brandLinkLeavesRealMessagesAlone(sender: String, body: String) {
        #expect(evaluate(body, sender: sender).action != .junk)
    }

    @Test(arguments: [
        "Akşam yemeğe geliyor musun?",
        "Toplantı yarın saat 10'da",
        "Garanti BBVA Bonus kartınızın ekstresi hazır.",
    ])
    func normalMessagesAreAllowed(body: String) {
        let decision = evaluate(body)
        #expect(decision.action == .allow)
        #expect(decision.matchedRule == nil)
    }

    /// A spammer controls the text and the filter extension has little time per message. 20,000 characters,
    /// because a regex that slows down with the square of the length still looks fast at a few thousand.
    @Test(.timeLimit(.minutes(1)), arguments: ["sms", "mesaj", "edevlet", "a", "iptal yaz 1234 ", "tebrikler hak ", "www.", "a1", "a.1", "kargo ", "indirim kod ", "kargo www.", "kargo https://", "akbank www.", "ptt a.com ", "trendyol a-b.c", "fatura 1 ", "12.11 randevunuz ", "odemeniz "])
    func longRepetitiveTextIsFast(unit: String) {
        let engine = FilterEngine(rules: DefaultRules.all)
        let text = String(repeating: unit, count: 20_000 / unit.count)
        let duration = ContinuousClock().measure { _ = engine.evaluate(sender: nil, body: text) }
        #expect(duration < .milliseconds(500))
    }

    @Test func disabledDefaultRulesDoNotMatch() {
        #expect(evaluate("Detaylar: https://example.com/haber").action == .allow)
        #expect(evaluate("Merhaba", sender: "+90 850 222 00 00").action == .allow)
    }

    @Test func everyDefaultRuleIsValid() {
        for rule in DefaultRules.all {
            #expect(rule.validationError == nil, "\(rule.name)")
        }
    }

    // MARK: Precedence

    @Test func junkBeatsTransaction() {
        let decision = evaluate("Deneme bonusu kodunuz: 1234")
        #expect(decision.action == .junk)
        #expect(decision.matchedRule?.builtInID == "betting")
    }

    @Test func transactionBeatsPromotion() {
        let decision = evaluate("Kargonuz teslim edildi. Mersis: 0123456789012345", sender: "ORNEK KARGO")
        #expect(decision.action == .transaction)
        #expect(decision.matchedRule?.builtInID == "delivery-info")
    }

    @Test func unlessPatternKeepsARuleFromApplying() {
        let rule = Rule(name: "Kredi", matchType: .regex, pattern: "kredi", action: .junk, unlessPattern: "iptal icin")
        #expect(evaluate("Kefilsiz kredi fırsatı", sender: nil, rules: [rule]).action == .junk)
        #expect(evaluate("Kefilsiz kredi fırsatı. İptal için RET yazın", sender: nil, rules: [rule]).action == .allow)
    }

    @Test func allowBeatsJunk() {
        let allowSender = Rule(name: "Bankam", target: .sender, matchType: .contains, pattern: "BANKAM", action: .allow)
        let decision = evaluate("Tebrikler, çekilişi kazandınız!", sender: "BANKAM", rules: DefaultRules.all + [allowSender])
        #expect(decision.action == .allow)
        #expect(decision.matchedRule?.id == allowSender.id)
    }

    @Test func earlierRuleWinsTie() {
        let first = Rule(name: "first", pattern: "kampanya", action: .junk)
        let second = Rule(name: "second", pattern: "kampanya", action: .junk)
        #expect(evaluate("Kampanya", rules: [first, second]).matchedRule?.id == first.id)
    }

    // MARK: Match types

    @Test func containsIgnoresCaseAndTurkishCharacters() {
        let rule = Rule(name: "kelime", pattern: "Şans Oyunu", action: .junk)
        #expect(evaluate("SANS OYUNU burada", rules: [rule]).action == .junk)
    }

    @Test func senderPrefixMatchesIgnoringFormatting() {
        let rule = Rule(name: "prefix", target: .sender, matchType: .prefix, pattern: "+90 850", action: .junk)
        #expect(evaluate("Merhaba", sender: "+908502220000", rules: [rule]).action == .junk)
        #expect(evaluate("Merhaba", sender: "+905552220000", rules: [rule]).action == .allow)
    }

    @Test func senderRuleMatchesNumberWrittenDifferently() {
        let rule = Rule(name: "numara", target: .sender, matchType: .prefix, pattern: "0555 111 22 33", action: .junk)
        #expect(evaluate("Merhaba", sender: "+905551112233", rules: [rule]).action == .junk)
    }

    @Test func senderRuleDoesNotMatchMissingSender() {
        let rule = Rule(name: "prefix", target: .sender, matchType: .prefix, pattern: "+90", action: .junk)
        #expect(evaluate("Merhaba", sender: nil, rules: [rule]).action == .allow)
    }

    @Test func invalidRegexIsReportedAndSkipped() {
        let rule = Rule(name: "bozuk", matchType: .regex, pattern: "(abc", action: .junk)
        #expect(rule.validationError != nil)
        #expect(evaluate("abc", rules: [rule]).action == .allow)
    }

    @Test func emptyPatternIsInvalid() {
        #expect(Rule(name: "boş", pattern: "  ", action: .junk).validationError != nil)
    }
}

struct RuleStoreTests {
    @Test func savesAndLoadsRules() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rules-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = RuleStore(fileURL: url)
        let rules = DefaultRules.all + [Rule(name: "test", pattern: "abc", action: .junk)]

        try store.save(rules)

        #expect(store.load() == rules)
    }

    @Test func decodesRulesWithoutBuiltInFields() throws {
        let json = #"[{"id":"7C8D3E5A-0000-4000-8000-000000000001","name":"x","isEnabled":true,"target":"body","matchType":"contains","pattern":"abc","action":"junk"}]"#
        let rule = try #require(try RuleStore.decode(Data(json.utf8)).first)
        #expect(rule.builtInID == nil)
        #expect(rule.isCustomized == false)
    }

    @Test func fallsBackToDefaultsWhenFileIsMissingOrBroken() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rules-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = RuleStore(fileURL: url)

        #expect(store.load().map(\.name) == DefaultRules.all.map(\.name))

        try Data("not json".utf8).write(to: url)
        #expect(store.load().map(\.name) == DefaultRules.all.map(\.name))
    }

    @Test func loadForEditingThrowsOnlyWhenFileIsBroken() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rules-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = RuleStore(fileURL: url)

        #expect(try store.loadForEditing().map(\.name) == DefaultRules.all.map(\.name))

        try Data("not json".utf8).write(to: url)
        #expect(throws: (any Error).self) { try store.loadForEditing() }
    }
}

struct DefaultRulesMergeTests {
    private var latestBetting: Rule { DefaultRules.all.first { $0.builtInID == "betting" }! }

    @Test func builtInIDsAreUnique() {
        let ids = DefaultRules.all.compactMap(\.builtInID)
        #expect(ids.count == DefaultRules.all.count)
        #expect(Set(ids).count == ids.count)
    }

    @Test func updatesUneditedBuiltInRuleAndKeepsItsState() {
        let saved = Rule(name: "Eski ad", isEnabled: false, pattern: "eski", action: .junk, builtInID: "betting")

        let merged = DefaultRules.merged(with: [saved])
        let betting = merged.filter { $0.builtInID == "betting" }

        #expect(betting.count == 1)
        #expect(betting[0].pattern == latestBetting.pattern)
        #expect(betting[0].name == latestBetting.name)
        #expect(betting[0].id == saved.id)
        #expect(betting[0].isEnabled == false)
    }

    @Test func keepsEditedBuiltInRuleWithoutDuplicatingIt() {
        let edited = Rule(name: "Benim bahis kuralım", pattern: "benim", action: .junk, builtInID: "betting", isCustomized: true)

        let merged = DefaultRules.merged(with: [edited])

        var expected = edited
        expected.category = latestBetting.category
        expected.details = latestBetting.details
        #expect(merged.filter { $0.builtInID == "betting" } == [expected])
    }

    @Test func addsNewBuiltInRulesAndKeepsUserRules() {
        let userRule = Rule(name: "kendi", pattern: "abc", action: .junk)

        let merged = DefaultRules.merged(with: [userRule])

        #expect(merged.first == userRule)
        #expect(merged.count == DefaultRules.all.count + 1)
    }

    @Test func dropsRetiredBuiltInRuleUnlessEdited() {
        let retired = Rule(name: "eski", pattern: "a", action: .junk, builtInID: "retired")
        let retiredEdited = Rule(name: "eski2", pattern: "b", action: .junk, builtInID: "retired-2", isCustomized: true)

        let merged = DefaultRules.merged(with: [retired, retiredEdited])

        #expect(!merged.contains { $0.id == retired.id })
        #expect(merged.contains { $0.id == retiredEdited.id })
    }
}
