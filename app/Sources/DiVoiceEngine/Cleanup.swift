import Foundation

public enum CleanupPath: String, Codable, Sendable {
  case fast
  case llm
  case fastFallback = "fast_fallback"
}

public struct CleanupResult: Sendable, Equatable {
  public var text: String
  public var path: CleanupPath
  public var model: String?
  public var ttftMs: Double?
  public var ms: Double
  public var error: String?
  /// The model's answer when a guard rejected it: for the bench, never logged.
  public var discarded: String? = nil
}

/// Turns the raw transcript into the text the user meant to write.
public enum Cleanup {
  /// Words that need the model even in a short sentence: fillers, self-corrections
  /// and dictated punctuation.
  private static let needsModelPattern = TextTools.regex(
    "(?<![\\p{L}])("
      + [
        "e+h+m+", "u+h*m+", "e+h+", "m+h*m+", "cioè", "tipo", "anzi", "aspetta", "volevo dire", "scusa", "scusate",
        "virgola", "punto", "a capo", "nuova riga", "nuovo paragrafo", "due punti", "parentesi", "virgolette",
        "chiocciola", "u+m+", "u+h+", "erm", "i mean", "sorry", "actually", "comma", "period", "new line",
        "new paragraph", "question mark",
      ].joined(separator: "|") + ")(?![\\p{L}])",
    ignoreCase: true)
  private static let repeatedWord = TextTools.regex("(?<![\\p{L}])(\\p{L}+)\\s+\\1(?![\\p{L}])", ignoreCase: true)
  private static let answerPrefix = TextTools.regex("^(testo( pulito| finale)?|((cleaned|final) )?text|output)\\s*:\\s*", ignoreCase: true)
  private static let finalPeriod = TextTools.regex("(?<!\\.)\\.$")

  public static func needsModel(_ raw: String, fastPathMaxWords: Int) -> Bool {
    if fastPathMaxWords <= 0 { return true }
    if TextTools.wordCount(raw) > fastPathMaxWords { return true }
    return TextTools.matches(needsModelPattern, raw) || TextTools.matches(repeatedWord, raw)
  }

  /// Deterministic cleanup for short sentences and as a safety net.
  public static func fastClean(_ raw: String, entries: [VocabularyEntry], category: AppCategory, insertion: Insertion = .start) -> String {
    var text = Vocabulary.applyAliases(TextTools.collapseWhitespace(raw).trimmingCharacters(in: .whitespacesAndNewlines), entries)
    text = dropDisfluencies(text)
    guard let first = text.first else { return text }
    // Mid-sentence the case stays: it could be a proper name.
    if insertion == .start { text = String(first).uppercased(with: Locale(identifier: "it")) + text.dropFirst() }
    if category == .personalChat {
      text = finalPeriod.stringByReplacingMatches(in: text, range: TextTools.fullRange(text), withTemplate: "")
    }
    return text
  }

  /// `raw`, when given, is the transcript: what the model dropped of it by mistake comes back.
  static func postProcess(_ output: String, raw: String? = nil, entries: [VocabularyEntry]) -> String {
    var text = output.trimmingCharacters(in: .whitespacesAndNewlines)
    text = answerPrefix.stringByReplacingMatches(in: text, range: TextTools.fullRange(text), withTemplate: "")
    // A whole answer wrapped in quotes: drop them, unless the same quote also appears inside.
    if let first = text.first, let last = text.last, text.count >= 2, "\"“«`".contains(first), "\"”»`".contains(last) {
      let inner = text.dropFirst().dropLast()
      if !inner.contains(first) { text = inner.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    if let raw {
      text = restoreNames(text, raw: raw)
      text = restoreClosing(text, raw: raw)
      text = restoreFinalMark(text, raw: raw)
    }
    return Vocabulary.applyAliases(text, entries)
  }

  /// A dictation that ends in a question (or an exclamation) still does when the model dropped
  /// the mark, as casual styles and mid-sentence insertions lead small models to: same last word,
  /// no punctuation after it.
  static func restoreFinalMark(_ text: String, raw: String) -> String {
    let raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let mark = raw.last, mark == "?" || mark == "!", let last = text.last, last.isLetter || last.isNumber,
      let spoken = TextTools.words(raw).last, TextTools.words(text).last == spoken
    else { return text }
    return text + String(mark)
  }

  private static let closings = [
    "grazie", "saluti", "un saluto", "un caro saluto", "cordiali saluti", "distinti saluti", "a presto", "buona giornata",
    "buona serata", "buon lavoro", "thanks", "thank you", "best", "kind regards", "regards", "cheers",
  ]
  private static let wordPattern = TextTools.regex("[\\p{L}\\p{N}]+")

  /// A dictated closing ("Grazie, Giulia.") stays when the model dropped it, as small models do
  /// with an email's last line, in whole or keeping only the name: the guard would otherwise
  /// discard the whole cleanup for the missing name. Only when the answer ends where the
  /// dictation did before its closing, so a closing the model moved or reworded is left alone.
  static func restoreClosing(_ text: String, raw: String) -> String {
    let raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let body = raw.dropLast()
    guard let cut = body.lastIndex(where: { ".!?\n".contains($0) }) else { return text }
    let closing = raw[body.index(after: cut)...].trimmingCharacters(in: .whitespacesAndNewlines)
    let lower = closing.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!"))
    guard closings.contains(where: { lower == $0 || lower.hasPrefix($0 + " ") || lower.hasPrefix($0 + ",") })
    else { return text }
    let words = { (s: String) -> [(String, Range<String.Index>)] in
      wordPattern.matches(in: s, range: TextTools.fullRange(s)).compactMap { m in
        Range(m.range, in: s).map { (s[$0].lowercased(), $0) }
      }
    }
    let closingWords = words(closing).map(\.0)
    guard (1...5).contains(closingWords.count), let before = words(String(raw[...cut])).last?.0 else { return text }
    var found = words(text)
    // The model kept the end of the closing (the name) but not its start: take it out first.
    var kept = 0
    while kept < closingWords.count - 1, kept < found.count,
      found[found.count - 1 - kept].0 == closingWords[closingWords.count - 1 - kept]
    { kept += 1 }
    var head = text
    if kept > 0 {
      head = String(text[..<found[found.count - kept].1.lowerBound])
      found.removeLast(kept)
    }
    guard found.last?.0 == before else { return text }
    head = head.trimmingCharacters(in: .whitespacesAndNewlines)
    guard head.contains("\n\n") else { return head + " " + closing }
    // An email laid out by the model: the closing on its own line, the name below it.
    if let comma = closing.firstIndex(of: ",") {
      let name = closing[closing.index(after: comma)...].trimmingCharacters(in: .whitespaces)
      let signature = name.hasSuffix(".") ? String(name.dropLast()) : name
      if !signature.isEmpty { return head + "\n\n" + closing[...comma] + "\n" + signature }
    }
    return head + "\n\n" + closing
  }

  /// Names said mid-sentence keep their capitals when a casual style lowercased the whole text
  /// ("ci vediamo a torino con giulia"). An answer with any capital letter decided its own case.
  static func restoreNames(_ text: String, raw: String) -> String {
    guard !text.contains(where: \.isUppercase) else { return text }
    let names = Set(TextTools.capitalizedWords(raw).filter { !courtesy.contains($0.lowercased()) })
    var text = text
    for name in names {
      let lower = name.lowercased()
      guard lower != name else { continue }
      let pattern = TextTools.regex("(?<![\\p{L}\\p{N}'’])\(TextTools.escape(lower))(?![\\p{L}\\p{N}])")
      text = pattern.stringByReplacingMatches(
        in: text, range: TextTools.fullRange(text), withTemplate: NSRegularExpression.escapedTemplate(for: name))
    }
    return text
  }

  // MARK: Disfluencies without a model

  /// Hesitations as speech recognition writes them: "eh", "ehm", "eeeh", "uhm", "mmm", "uh".
  private static let hesitation = "(?<![\\p{L}\\p{N}])(?:e+h+m*|e+m+|u+h*m+|u+h+|m+h*m+)(?![\\p{L}\\p{N}])"
  /// At the start of a sentence and followed by a comma ("Ehm, io"): the next word takes its capital.
  private static let leadingHesitation = TextTools.regex(
    "(^|[.!?…]\\s+)((?:\(hesitation)\\s*,\\s*)+)(\\p{Ll})", ignoreCase: true)
  /// Set off by commas ("il, eh, treno") or by a comma before the end of a sentence. A bare
  /// "mm" or "um" may be a unit or a word of another language: it stays.
  private static let hesitations: [(NSRegularExpression, String)] = [
    (TextTools.regex("\\s*,\\s*(?:\(hesitation)\\s*,\\s*)+(?=\\S)", ignoreCase: true), " "),
    (TextTools.regex("\\s*,\\s*(?:\(hesitation)\\s*,\\s*)*\(hesitation)(?=\\s*[.!?…]|\\s*$)", ignoreCase: true), ""),
  ]
  /// A word cut off and started again, as the next word ("abbiamo-- abbiamo capito",
  /// "con-- concordate"): the cut goes when that word starts with the same letter.
  private static let cutOff = TextTools.regex("(?<![\\p{L}\\p{N}])(\\p{L}+)--\\s*(?=([\\p{L}\\p{N}]))")
  /// A short word said twice, "un, un termine"; "no, no" and "sì, sì" are meant.
  private static let stutter = TextTools.regex("(?<![\\p{L}\\p{N}])(\\p{L}{1,3}),\\s+\\1(?![\\p{L}\\p{N}])", ignoreCase: true)
  private static let meantTwice: Set<String> = ["no", "sì", "si", "ok", "dai", "yes"]
  private static let spaceBeforePunctuation = TextTools.regex("\\s+([,.;:!?…])")

  /// What the model would remove for sure, for when there is no model answer: hesitations set
  /// off by commas, cut off words started again and short words said twice. Everything else
  /// stays as it was transcribed.
  static func dropDisfluencies(_ text: String) -> String {
    var text = text
    let ns = { (text: String) in text as NSString }
    // Sentence starts: "Ehm, io purtroppo" becomes "Io purtroppo".
    text = leadingHesitation.matches(in: text, range: TextTools.fullRange(text)).reversed().reduce(text) { text, match in
      let source = ns(text)
      var next = source.substring(with: match.range(at: 3))
      if source.substring(with: match.range(at: 2)).first?.isUppercase == true { next = next.uppercased() }
      return source.replacingCharacters(in: match.range, with: source.substring(with: match.range(at: 1)) + next)
    }
    for (regex, template) in hesitations {
      text = regex.stringByReplacingMatches(in: text, range: TextTools.fullRange(text), withTemplate: template)
    }
    text = cutOff.matches(in: text, range: TextTools.fullRange(text)).reversed().reduce(text) { text, match in
      let source = ns(text)
      let cut = source.substring(with: match.range(at: 1))
      let next = source.substring(with: match.range(at: 2))
      guard cut.prefix(1).lowercased() == next.lowercased() else { return text }
      return source.replacingCharacters(in: match.range, with: "")
    }
    text = stutter.matches(in: text, range: TextTools.fullRange(text)).reversed().reduce(text) { text, match in
      let source = ns(text)
      let word = source.substring(with: match.range(at: 1))
      return meantTwice.contains(word.lowercased()) ? text : source.replacingCharacters(in: match.range, with: word)
    }
    text = TextTools.collapseWhitespace(text)
    text = spaceBeforePunctuation.stringByReplacingMatches(in: text, range: TextTools.fullRange(text), withTemplate: "$1")
    return text.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",")))
  }

  /// Guards against answers that are not a cleanup (for example the model replying to the text).
  static func looksWrong(_ output: String, raw: String) -> Bool {
    wrongness(output, raw: raw) != nil
  }

  /// Which guard an answer fails, for the warning (never the answer itself).
  static func wrongness(_ output: String, raw: String) -> String? {
    let o = output.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
    let r = raw.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count
    if o == 0 { return "empty" }
    if Double(o) > Double(r) * 2 + 60 { return "too long" }
    if r > 40 && Double(o) < Double(r) * 0.35 { return "too short" }
    if looksTranslated(output, raw: raw) { return "translated" }
    if echoesPrompt(output) { return "echoes the prompt" }
    return nil
  }

  private static let promptLabel = TextTools.regex(
    "(?m)^[ \\t]*(target app|app di destinazione|app target|style|stile|transcript language|lingua della trascrizione|transcript|trascrizione|position|posizione)[ \\t]*:",
    ignoreCase: true)

  /// The model wrote back the message it got (its labels, maybe translated) instead of the text.
  static func echoesPrompt(_ output: String) -> Bool {
    if output.contains("<<<") || output.contains(">>>") { return true }
    let labels = promptLabel.matches(in: output, range: TextTools.fullRange(output)).compactMap { match in
      Range(match.range(at: 1), in: output).map { output[$0].lowercased() }
    }
    return Set(labels).count >= 2
  }

  /// Greetings and sign-offs: the user says them, the cleanup never adds them.
  static let greetings: Set<String> = [
    "ciao", "salve", "buongiorno", "buonasera", "buonanotte", "gentile", "gentilissimo", "gentilissima", "gentilissimi",
    "caro", "cara", "cari", "care", "cordiali", "cordialmente", "saluti", "salutoni", "hi", "hello", "hey", "dear",
    "regards", "sincerely", "cheers", "bonjour", "salut", "hola", "hallo",
  ]
  /// Words the cleanup drops on purpose: they don't count as words it replaced.
  private static let fillers: Set<String> = [
    "eh", "ehm", "em", "uhm", "um", "uh", "mh", "mm", "mmm", "cioè", "tipo", "allora", "niente", "praticamente", "insomma",
    "like", "so", "basically",
  ]
  /// Capitalized in courtesy forms ("La ringrazio"), not names.
  private static let courtesy: Set<String> = ["lei", "le", "la", "lo", "suo", "sua", "suoi", "sue", "loro", "voi", "vi", "vostro", "vostra"]
  /// Words that take back what was just said: then a name can go on purpose.
  private static let selfCorrection = TextTools.regex(
    "(?<![\\p{L}])(anzi|no|aspetta|volevo dire|scusa|scusate|i mean|actually|sorry|wait)(?![\\p{L}])", ignoreCase: true)

  /// Guards against a cleanup that changes who or what the text is about: a greeting or a
  /// sign-off the user didn't say, a name that isn't in the transcript (taken from the screen, a
  /// learned preference or nowhere), or a name of the transcript that's gone. A word the model
  /// fixed (a misheard name or greeting, close to the word it replaced), the dictionary's terms
  /// and the words of the user's own instructions are fine.
  static func addsUnsaidWords(_ output: String, raw: String, entries: [VocabularyEntry], style: String = "") -> Bool {
    let raw = Vocabulary.applyAliases(raw, entries)
    let spoken = TextTools.words(raw)
    let spokenSet = Set(spoken)
    let written = TextTools.words(output)
    let writtenSet = Set(written)
    var allowed = Set(entries.filter(\.enabled).flatMap { TextTools.words($0.term) })
    if let own = StylePreferences.ownInstructions(in: style) { allowed.formUnion(TextTools.words(own)) }
    // Spoken words the output doesn't have: the ones the model may have fixed.
    let replaced = Set(spoken.filter { !writtenSet.contains($0) && !fillers.contains($0) })
    // A name the model wrote as one word or split ("Monte Verde" ↔ "Monteverde").
    let spokenJoined = Set(zip(spoken, spoken.dropFirst()).map { $0 + $1 })
    let writtenJoined = Set(zip(written, written.dropFirst()).map { $0 + $1 })
    let isFix = { (word: String) in
      replaced.contains { TextTools.isClose(word, $0) } || spokenJoined.contains(word)
        || writtenJoined.contains { $0.contains(word) && spokenSet.contains($0) }
    }

    for word in written where !spokenSet.contains(word) && !allowed.contains(word) {
      if greetings.contains(word), !isFix(word) { return true }
    }
    for token in TextTools.capitalizedWords(output) {
      let word = token.lowercased()
      guard !spokenSet.contains(word), !allowed.contains(word), !courtesy.contains(word) else { continue }
      if !isFix(word) { return true }
    }
    // A name said mid-sentence that's gone, unless the user took something back.
    if !TextTools.matches(selfCorrection, raw) {
      for token in TextTools.capitalizedWords(raw) {
        let word = token.lowercased()
        guard !writtenSet.contains(word), !courtesy.contains(word), !writtenJoined.contains(word) else { continue }
        let joined = written.contains { $0.contains(word) && spokenJoined.contains($0) }
        if !joined, !written.contains(where: { TextTools.isClose(word, $0) }) { return true }
      }
    }
    return false
  }

  /// Cleanup keeps the spoken words: a translation (which small models sometimes do
  /// despite the prompt) shares almost none of them.
  static func looksTranslated(_ output: String, raw: String) -> Bool {
    let spoken = Set(TextTools.words(raw))
    let written = TextTools.words(output)
    guard spoken.count >= 4, written.count >= 4 else { return false }
    let kept = written.filter { spoken.contains($0) }.count
    return Double(kept) < Double(written.count) * 0.5
  }

  /// Seconds for the model's answer: 8, and one more for every 400 characters, so that a long
  /// dictation gets cleaned too (at most 30; an organization's server stops at 20 anyway).
  public static func timeout(chars: Int) -> Double {
    min(30, 8 + Double(chars) / 400)
  }

  public struct Request: Sendable {
    public var raw: String
    public var entries: [VocabularyEntry]
    public var category: AppCategory
    public var style: String
    public var appName: String?
    public var insertion: Insertion
    /// Per-user key for the provider's prompt cache.
    public var cacheKey: String
    public var settings: ChatSettings
    public var fastPathMaxWords: Int
    /// Context from the screen (`DictationContext`), never part of the answer.
    public var textBefore: String? = nil
    public var screenText: String? = nil
  }

  public static func run(_ request: Request, chat: ChatService, now: EngineClock = EngineClocks.monotonic) async -> CleanupResult {
    let started = now()
    let raw = request.raw
    // Mid-sentence the model decides the case (proper name or not).
    if request.insertion == .start, !needsModel(raw, fastPathMaxWords: request.fastPathMaxWords) {
      return CleanupResult(
        text: fastClean(raw, entries: request.entries, category: request.category, insertion: request.insertion),
        path: .fast, ms: now() - started)
    }
    let model = request.settings.model
    let call = ChatCall(
      model: model,
      messages: Prompts.cleanup(
        dictionary: Vocabulary.promptList(request.entries), raw: raw, appName: request.appName,
        category: request.category, style: request.style, insertion: request.insertion,
        language: TextTools.dominantLanguage(raw), textBefore: request.textBefore, screenText: request.screenText),
      temperature: 0,
      maxTokens: raw.utf16.count / 2 + 64,
      reasoning: request.settings.reasoning ?? WantedReasoning.cleanup,
      prediction: request.settings.prediction ? raw : nil,
      cacheKey: "divoice-cleanup-\(request.cacheKey)",
      fastTier: request.settings.fastTier)
    let fallback = { fastClean(raw, entries: request.entries, category: request.category, insertion: request.insertion) }
    do {
      let result = try await chat.stream(call, timeout: timeout(chars: raw.utf16.count), onDelta: nil)
      let text = postProcess(result.text, raw: raw, entries: request.entries)
      let wrong =
        wrongness(text, raw: raw)
        ?? (addsUnsaidWords(text, raw: raw, entries: request.entries, style: request.style) ? "adds or drops a name or greeting" : nil)
      if let wrong {
        return CleanupResult(
          text: fallback(), path: .fastFallback, model: model, ttftMs: result.ttftMs, ms: now() - started,
          error: "model answer discarded: \(wrong)", discarded: text)
      }
      return CleanupResult(text: text, path: .llm, model: model, ttftMs: result.ttftMs, ms: now() - started)
    } catch {
      return CleanupResult(text: fallback(), path: .fastFallback, model: model, ms: now() - started, error: errorMessage(error))
    }
  }
}

/// Reasoning wanted by each step; the client maps it to what the model accepts.
enum WantedReasoning {
  static let cleanup = ReasoningLevel.none
  static let scribe = ReasoningLevel.low
  static let classifier = ReasoningLevel.none
}

public struct ScribeResult: Sendable, Equatable {
  public var text: String
  public var model: String
  public var ttftMs: Double?
  public var ms: Double
}

/// Writes a draft from a spoken instruction, or rewrites the selected text.
public enum Scribe {
  /// The request for a draft or a rewrite (also used by Verify and the bench).
  public static func call(_ input: Prompts.ScribeInput, settings: ChatSettings, maxTokens: Int? = nil) -> ChatCall {
    ChatCall(
      model: settings.model, messages: Prompts.scribe(input), temperature: temperature(input),
      maxTokens: maxTokens ?? Self.maxTokens(chars: length(input)),
      reasoning: settings.reasoning ?? WantedReasoning.scribe, fastTier: settings.fastTier)
  }

  /// What Scribe reads and rewrites: the dictation and the selected text.
  static func length(_ input: Prompts.ScribeInput) -> Int {
    input.instruction.utf16.count + (input.selectedText?.utf16.count ?? 0)
  }

  /// Seconds for the whole answer: a minute, and one more for every 40 characters, because the
  /// model reads, thinks about and rewrites all of a long dictation (at most 5 minutes).
  public static func timeout(chars: Int) -> Double {
    min(300, 60 + Double(chars) / 40)
  }

  /// Room for the answer: a rewrite is about as long as what it rewrites, a draft can be longer.
  static func maxTokens(chars: Int) -> Int {
    max(1_500, chars / 2 + 500)
  }

  /// A free rewrite of what was dictated gets more room than an edit of a selection
  /// (shorten, translate, fix), which should stay close to the instruction.
  static func temperature(_ input: Prompts.ScribeInput) -> Double {
    let refining = input.history.contains { $0.role == .assistant }
    let selection = input.selectedText?.isEmpty == false
    return refining || selection ? 0.2 : 0.4
  }

  public static func run(
    _ input: Prompts.ScribeInput, entries: [VocabularyEntry], settings: ChatSettings, chat: ChatService,
    onDelta: (@Sendable (String) -> Void)?
  ) async throws -> ScribeResult {
    let call = call(input, settings: settings)
    let result = try await chat.stream(call, timeout: timeout(chars: length(input)), onDelta: onDelta)
    return ScribeResult(
      text: Vocabulary.applyAliases(result.text.trimmingCharacters(in: .whitespacesAndNewlines), entries),
      model: settings.model, ttftMs: result.ttftMs, ms: result.totalMs)
  }
}

/// Decides whether a user's correction is about vocabulary (a name, brand, term) and returns
/// the term to learn, taken from the correction itself. It streams, so it also works through an
/// organization's server, which relays only streams and doesn't pass `response_format`: the JSON
/// is asked for in the prompt and read leniently.
public enum CorrectionClassifier {
  public static func learnedTerm(
    original: String, corrected: String, sentence: String?, settings: ChatSettings, chat: ChatService
  ) async throws -> String? {
    let call = ChatCall(
      model: settings.model, messages: Prompts.correction(original: original, corrected: corrected, sentence: sentence),
      temperature: 0, maxTokens: 80, reasoning: WantedReasoning.classifier)
    let content = try await chat.stream(call, timeout: 15, onDelta: nil).text
    guard let verdict = lenientJSON(content), verdict["vocabulary"] as? Bool == true,
      let term = (verdict["term"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !term.isEmpty,
      corrected.lowercased().contains(term.lowercased())
    else { return nil }
    return term
  }

  /// The first JSON object in a text, also inside a code block or after a sentence.
  static func lenientJSON(_ text: String) -> [String: Any]? {
    guard let open = text.firstIndex(of: "{"), let close = text.lastIndex(of: "}"), open < close else { return nil }
    return JSON.object(String(text[open...close]))
  }
}
