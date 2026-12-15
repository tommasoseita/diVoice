import Foundation
import Testing

@testable import DiVoiceEngine

/// What the cleanup keeps from the transcript when the model drops it, what it removes without a
/// model, and what diVoice learns from corrections.
@Suite("Dictation quality")
struct QualityTests {
  // MARK: Questions and names survive the style

  @Test func aDroppedQuestionMarkComesBack() {
    let raw = "Ho letto il tuo messaggio. Ci vediamo alle sei?"
    #expect(Cleanup.postProcess("ho letto il tuo messaggio, ci vediamo alle sei", raw: raw, entries: []) == "ho letto il tuo messaggio, ci vediamo alle sei?")
    #expect(Cleanup.postProcess("Ci vediamo alle sei?", raw: raw, entries: []) == "Ci vediamo alle sei?")
    // The model ended it otherwise, or the text no longer ends with the question.
    #expect(Cleanup.postProcess("Ci vediamo alle sei.", raw: raw, entries: []) == "Ci vediamo alle sei.")
    #expect(Cleanup.postProcess("Ho letto il tuo messaggio", raw: raw, entries: []) == "Ho letto il tuo messaggio")
    #expect(Cleanup.postProcess("Arrivo tra poco", raw: "Arrivo tra poco.", entries: []) == "Arrivo tra poco")
    #expect(Cleanup.postProcess("che bello", raw: "Che bello!", entries: []) == "che bello!")
  }

  @Test func aDroppedClosingComesBack() {
    let raw = "Ciao a tutti, vi mando il verbale di oggi. Ditemi entro venerdì se manca qualcosa. Grazie, Giulia."
    let body = "Ciao a tutti,\n\nvi mando il verbale di oggi.\n\nDitemi entro venerdì se manca qualcosa."
    let email = body + "\n\nGrazie,\nGiulia"
    // Dropped whole, or with only the name kept: back on its own lines, and the guard is happy.
    #expect(Cleanup.postProcess(body, raw: raw, entries: []) == email)
    #expect(Cleanup.postProcess(body + "\n\nGiulia", raw: raw, entries: []) == email)
    #expect(!Cleanup.addsUnsaidWords(email, raw: raw, entries: []))
    // Kept by the model: nothing changes.
    #expect(Cleanup.postProcess(email, raw: raw, entries: []) == email)
    #expect(Cleanup.postProcess(body + "\n\nGrazie, Giulia", raw: raw, entries: []) == body + "\n\nGrazie, Giulia")
    // Without an email's layout, it goes on the same line.
    #expect(
      Cleanup.postProcess("Ditemi entro venerdì se manca qualcosa.", raw: "Ditemi entro venerdì se manca qualcosa. Grazie.", entries: [])
        == "Ditemi entro venerdì se manca qualcosa. Grazie.")
    // Not a closing, or the answer doesn't end where the dictation did: left alone.
    #expect(
      Cleanup.postProcess("Ditemi entro venerdì.", raw: "Ditemi entro venerdì. Poi ne parliamo.", entries: []) == "Ditemi entro venerdì.")
    #expect(
      Cleanup.postProcess("Fatemi sapere.", raw: "Ditemi entro venerdì. Grazie, Giulia.", entries: []) == "Fatemi sapere.")
  }

  @Test func namesComeBackOnlyWhenTheWholeTextWasLowercased() {
    let raw = "Sabato sei a Torino con Giulia Bianchi? Le scrivo io."
    #expect(
      Cleanup.postProcess("sabato sei a torino con giulia bianchi? le scrivo io", raw: raw, entries: [])
        == "sabato sei a Torino con Giulia Bianchi? le scrivo io")
    // An answer with capitals decided its own case: a name that is also a word stays as written.
    #expect(Cleanup.restoreNames("Ha detto che è serena", raw: "Ha detto Serena che è serena") == "Ha detto che è serena")
    // Inside other words, and courtesy forms, nothing changes.
    #expect(Cleanup.restoreNames("torinese e giulia", raw: "Vado a Torino da Giulia") == "torinese e Giulia")
    #expect(Cleanup.restoreNames("la ringrazio", raw: "Gentile dottore, La ringrazio") == "la ringrazio")
  }

  @Test func aNameWrittenAsOneWordOrSplitIsNotAnAddedName() {
    let raw = "Domani passo da Monte Verde per la consegna."
    #expect(!Cleanup.addsUnsaidWords("Domani passo da Monteverde per la consegna.", raw: raw, entries: []))
    #expect(!Cleanup.addsUnsaidWords("Domani passo da Monte Verde per la consegna.", raw: "Domani passo da Monteverde per la consegna.", entries: []))
    // Another name is still caught.
    #expect(Cleanup.addsUnsaidWords("Domani passo da Montebello per la consegna.", raw: raw, entries: []))
  }

  @Test func aDiscardedAnswerSaysWhichGuardFailed() {
    #expect(Cleanup.wrongness("", raw: "ciao") == "empty")
    #expect(Cleanup.wrongness("Testo\n<<<\naltro\n>>>", raw: "testo") == "echoes the prompt")
    #expect(Cleanup.wrongness("Ci vediamo domani.", raw: "ci vediamo domani") == nil)
  }

  @Test func promptsKeepQuestionsAndNames() {
    let mid = Prompts.cleanup(dictionary: "", raw: "e poi?", appName: nil, category: .other, style: "", insertion: .mid)
    #expect(mid[1].content.contains("a final question or exclamation mark stays"))
    #expect(Prompts.cleanupSystem.contains("A question keeps its question mark"))
    let casual = Categories.tones[.personalChat]!.first { $0.id == "informal" }!.style
    #expect(casual.contains("question and exclamation marks stay"))
    #expect(casual.contains("names of people and places keep their capitals"))
  }

  // MARK: Without a model

  @Test func hesitationsSetOffByCommasGo() {
    #expect(Cleanup.dropDisfluencies("Ho preso il, eh, treno delle otto.") == "Ho preso il treno delle otto.")
    #expect(Cleanup.dropDisfluencies("Volevo, eh, dirti, eh, eh, una cosa.") == "Volevo dirti una cosa.")
    #expect(Cleanup.dropDisfluencies("Arrivo domani. Ehm, io purtroppo non ci sono.") == "Arrivo domani. Io purtroppo non ci sono.")
    #expect(Cleanup.dropDisfluencies("Eeehm, comunque va bene, eh.") == "Comunque va bene.")
    #expect(Cleanup.dropDisfluencies("I think, uhm, we can go") == "I think we can go")
  }

  @Test func wordsThatLookLikeHesitationsStay() {
    for text in [
      "Le ho detto che è meglio, e poi è andata.", "Il foro è largo 20 mm", "Um 10 Uhr kommt er", "Mora em Lisboa",
      "Bisogna fare il re-render della pagina", "Prima re-read, poi co-conduttore", "il co-founder e l'e-mail",
    ] {
      #expect(Cleanup.dropDisfluencies(text) == text)
    }
  }

  @Test func cutOffWordsStartedAgainGo() {
    #expect(Cleanup.dropDisfluencies("Quello che dobbiamo-- dobbiamo fare oggi") == "Quello che dobbiamo fare oggi")
    #expect(Cleanup.dropDisfluencies("due ordini con-- confermati ieri") == "due ordini confermati ieri")
    #expect(Cleanup.dropDisfluencies("cerchiamo un, un modo diverso") == "cerchiamo un modo diverso")
    // A cut before a different word may be meant, and so is a word said twice on purpose.
    #expect(Cleanup.dropDisfluencies("No-- aspetta, facciamo giovedì") == "No-- aspetta, facciamo giovedì")
    #expect(Cleanup.dropDisfluencies("ho scritto a tutti-- poi ho chiamato") == "ho scritto a tutti-- poi ho chiamato")
    #expect(Cleanup.dropDisfluencies("No, no, va bene così") == "No, no, va bene così")
  }

  @Test func theFallbackIsTidiedToo() {
    #expect(Cleanup.fastClean("ehm, ci vediamo, eh, domani", entries: [], category: .workChat) == "Ci vediamo domani")
  }

  // MARK: Learning

  @Test func onlyNearMissesBecomeWrongForms() {
    #expect(Vocabulary.isPlausibleAlias("zentrics", of: "Zentrix"))
    #expect(Vocabulary.isPlausibleAlias("centrix", of: "Zentrix"))
    #expect(Vocabulary.isPlausibleAlias("hub spot", of: "HubSpot"))
    #expect(Vocabulary.isPlausibleAlias("acme, labs", of: "Acme Labs"))
    #expect(!Vocabulary.isPlausibleAlias("bozza", of: "presentazione"))
    #expect(!Vocabulary.isPlausibleAlias("marta", of: "Nordex"))
    #expect(!Vocabulary.isPlausibleAlias("su aws", of: "AWS"))
  }

  @Test func typingOnNewLinesAfterAnEditIsNotPartOfIt() {
    let dictated = "ho finito il report te lo mando adesso va bene"
    let range = NSRange(location: 0, length: (dictated as NSString).length)
    let final = "ho finito il report. te lo mando adesso, va bene?\n- allegato"
    #expect(
      CorrectionDiff.find(baseline: dictated, inserted: range, final: final)
        == .rewrite(before: dictated, after: "ho finito il report. te lo mando adesso, va bene?"))
  }

  @Test func learnedLinesNeverCarryNamesOrPhrases() {
    let pairs = [
      CorrectionPair(before: "Ho scritto a Luigi Neri; arriva domani.", after: "Ho scritto a Luigi Neri, arriva domani"),
      CorrectionPair(before: "Domani; ci vediamo.", after: "Domani ci vediamo"),
    ]
    let lines = [
      "- Niente punto e virgola",
      "- Scrivere \"Neri\" con la maiuscola",
      "- Mettere \"arriva domani con il treno\" tra parentesi",
      "- Usare \"ok\" invece di \"va bene\"",
      "- Aggiungere i saluti in fondo",
    ]
    #expect(StyleLearning.acceptable(lines, pairs: pairs) == ["- Niente punto e virgola", "- Usare \"ok\" invece di \"va bene\""])
    #expect(StyleLearning.system(language: "Italian").contains("never for using it"))
  }
}
