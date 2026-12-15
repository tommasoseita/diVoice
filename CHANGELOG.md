# Changelog

All notable changes to diVoice. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [semantic versioning](https://semver.org).

## 0.6.6 — Questions keep their question mark

Corrected words no longer replace unrelated ones, questions keep their "?" and names their capitals.

### Fixed

- **A word you corrected once could be replaced in every dictation.** When you replaced a dictated word with a different one, diVoice learned it as a wrong form of the new word and replaced it from then on, even where it meant something else. Now a word becomes a form of a dictionary term only when it sounds like it ("hub spot" → "HubSpot"). **The learned forms that don't are removed once**; the terms stay in the dictionary.
- **The final question mark could disappear**, mostly with a casual tone and when dictating in the middle of a sentence. It now stays, and diVoice puts it back if the model drops it. The casual tone no longer writes names of people and places in lowercase, nor drops words that carry information.
- **Learned preferences could ask for the opposite of your corrections**, such as semicolons you kept removing, and could hold names and sentences from your texts. Now:
  - What you remove is learned as something to leave out.
  - Lines with names or quoted sentences are dropped.
  - What you go on typing on new lines after a correction isn't part of it.
  - **The preferences learned so far are cleared once**, including the ones you edited in Settings › Style.
- **A good cleanup could be discarded**, and the dictation went in with its "ehm"s, when the model dropped an email's closing ("Grazie, Giulia.") or wrote a dictated name joined or split ("Monte Verde" / "Monteverde"). The cleanup is now kept, with the closing put back on its own lines.
- **When Scribe didn't answer, the dictation went in as said**, with hesitations and cut-off words. It's now cleaned up like a normal dictation; History still marks it **Not rewritten**. Without a model, hesitations between commas and words cut off and repeated are also removed.
- Spacing was wrong after invisible characters that some apps leave in a field (zero-width spaces).

## 0.6.5 — Bluetooth headphones stay in music mode

With Bluetooth headphones, diVoice no longer loops, fails to start or quits.

### Fixed

- **With Bluetooth headphones diVoice could loop, fail to start or quit.** Preparing the headset's microphone between dictations switched it to its call profile, and each switch is a device change: diVoice prepared it again, the headset switched again, every second or so. The music in the headphones got worse, dictations failed with "the microphone changed while starting", and replacing the audio engine on every change could quit diVoice. Now:
  - A Bluetooth headset's microphone is opened only while you dictate and let go of right after, so the headphones go back to music mode.
  - A burst of device changes brings a microphone kept ready back on once, a second after the last change.
  - At the key press, while a headset is still switching profile, diVoice tries again for up to two seconds instead of failing.
  - A replaced audio engine is released only after 10 seconds, when macOS no longer uses it.

## 0.6.4 — Headphones can't block diVoice

Connecting headphones no longer freezes or quits diVoice.

### Fixed

- **diVoice could freeze or quit when headphones were connected, and then not open again.** diVoice set up the microphone on the same thread as its icon and menus, and before showing its icon: a headset that took long to answer, or changed format while diVoice set it up, left diVoice frozen with no icon, or quit it. Opening it again did nothing. Now:
  - The microphone is set up apart from the rest of diVoice. If it doesn't answer within 4 seconds, the dictation ends with "The microphone isn't responding", and diVoice stays usable.
  - A microphone that changes while it starts is reported as an error, and diVoice tries again, instead of quitting.
  - After headphones are connected or disconnected, a microphone kept ready waits a second for them to settle before it comes back on.
  - The menu-bar icon appears before anything else.
- **Opening diVoice while it was already running did nothing.** It now opens Settings (or the setup, if it isn't finished), so you can see diVoice is running even when its menu-bar icon is hidden.

## 0.6.3 — No more made-up greetings

diVoice no longer adds greetings, signatures or names you didn't say.

### Fixed

- **diVoice added greetings and names you didn't say.** A full name dictated on its own came out as "Ciao" and the first name, a reply got someone else's signature, and an unfinished sentence got a word from the screen. The preferences learned from your corrections could ask for greetings and signatures, and they were learned from edits that weren't corrections. Now:
  - Learning keeps only how your words are written (punctuation, line breaks, formality, words you keep replacing), and only what at least two corrections show. It never keeps greetings, sign-offs, signatures or names.
  - Learning happens only in email, chat and document apps, not in other apps (search fields, forms, AI assistants) or code.
  - Going on typing after the dictated text no longer counts as a correction, even when you first delete its final period.
  - A cleanup that adds a greeting or a name you didn't say, or drops a name you said, is discarded: diVoice inserts your dictation as you said it, tidied. Your dictionary and your own instructions in Settings › Style can still add words, such as a signature.
  - The preferences learned so far are cleared once.
- **A cleanup could start with its own instructions** ("Target app: … Style: … Transcript:") before your text. It's now discarded.

## 0.6.2 — The microphone is always ready

The first words are never cut, and corrections made just before sending a chat message are learned.

### Added

- **The microphone is always ready, so the first words aren't cut.** The microphone used to turn on at the key press, which takes about 0.2 seconds (up to 0.5), and words said meanwhile were lost. Now:
  - Between dictations it stays on and keeps only the last half second, in memory and overwritten.
  - When you press the key, that half second starts the dictation.
  - It goes off while the Mac sleeps, its screen is off or it's locked.
  - It's never kept on with a Bluetooth headset, whose sound it would lower.
  - macOS shows its microphone indicator. **Settings › General › Keep the microphone ready** turns it off.

### Fixed

- **Corrections made just before sending a chat message weren't learned.** diVoice read the field once a second, and a chat empties it as soon as you press Return. Now the field is also read the moment you press Return, before the app sends the message. The watch then ends once the message is sent.

## 0.6.1 — Long dictations are never lost

### Fixed

- **A long Scribe dictation could be lost.** Scribe had one minute to answer, however long the dictation. When it ran out, the transcript was thrown away. Now:
  - Scribe gets more time for longer dictations, up to five minutes.
  - If Scribe still fails, diVoice inserts your dictation as you said it, tidied but not rewritten. History marks it **Not rewritten**.
  - If Scribe was rewriting a selection, nothing replaces it: what you said stays in History.
  - The cleanup of long dictations also gets more time.
  - The app waits longer for long recordings before giving up.

  Through an organization's server, Scribe also stops at the server's own limit: 90 seconds up to diServer 0.6.0. Past it, the dictation goes in as above.

## 0.6.0 — Your own AI server

Cleanup and Scribe on any OpenAI-compatible server, and the transcription provider at the first launch. Contributed by Luca Sartoni ([#1](https://github.com/tommasoseita/diVoice/pull/1)).

### Added

- **OpenAI-compatible servers for cleanup and Scribe.** Point diVoice at a LiteLLM proxy, Ollama or any other server with OpenAI's chat completions API: type its address and key in Settings › Models, choose **OpenAI-compatible** for Cleanup or Scribe and type the model name. Personal mode only.
- **ElevenLabs at the first launch.** The setup now asks which provider transcribes, so you can choose ElevenLabs and paste its key there, without opening the settings.

## 0.5.3 — Scribe v3

ElevenLabs's newest transcription models.

### Changed

- **ElevenLabs transcribes with Scribe v3**, released on 10 November 2026: `scribe_v3_live` while you speak and `scribe_v3` at release. Settings still on the old Scribe v2 defaults move to v3; a model you typed yourself stays. Scribe v2 remains available in the model fields. It works through an organization's server too, with no change to diServer.

## 0.5.2 — Hands-free fix

### Fixed

- **The double tap of Fn didn't start hands-free dictation.** Right after a quick tap of 🌐/Fn, macOS reports that tap as a key of its own, which diVoice took for typing and so ended the double tap. It's now ignored.

## 0.5.1 — Hands-free

Dictate without holding Fn.

### Added

- **Hands-free dictation.** Double-tap Fn and speak without holding it; press Fn once to finish and the text is processed as usual. With Ctrl held, the double tap starts Scribe hands-free. The overlay shows which key finishes it, Esc cancels, and it ends by itself just before 10 minutes.

## 0.5.0 — Context and style

diVoice reads the conversation, writes in the tone you choose for each kind of app, and learns from your corrections.

### Added

- **The conversation on screen as context.** When you start dictating, diVoice reads the text before the cursor and the window around the field (the thread, the recipient, the subject), to spell names as they appear there, keep the conversation's "tu" or "Lei" and continue what you've written. Names on screen also guide the transcription. The text goes only to the AI provider and is never saved; password fields are never read. **Settings › General › Use the text on screen as context** turns it off.
- **Settings › Style:** a tone for each kind of app (email: Formal, Cordial or Direct; work chat: Professional, Direct or Informal; personal chat: Natural or Informal; documents: Polished or Notes), your own instructions for each, and apps or websites assigned to a kind.
- **Learning from your corrections.** Fix a name after a dictation and it joins your dictionary; after five corrections in a kind of app, diVoice notes how you like to write there and writes that way. The learned lines can be edited or forgotten in Settings › Style.
- **ElevenLabs Scribe v2** for transcription, with your dictionary as keyterms (at most 100, so no request pays ElevenLabs' 20-second minimum). In an organization it needs [diServer](https://github.com/tommasoseita/diServer) 0.6.0 or later, which also counts Scribe dictations in the team statistics.
- History shows the kind of app diVoice recognized, and Latency how much context each dictation read on screen.

### Changed

- **Scribe rewrites for real:** even a short message comes out rephrased and better written, in the app's tone and fitting the conversation. It still adds no facts and never carries out what you dictate.

### Fixed

- The Team page kept showing the numbers of the first time it opened: it now reloads after each dictation and when diVoice comes back to the front.

## 0.4.2 — Pilot update

Emails that read like emails, a history of your dictations, and team statistics that no longer miss dictations.

### Added

- **History:** **Settings › History** (also **History…** in the menu bar) lists your dictations from the last 7 days. Copy a text again, or take back what you said before the cleanup to rewrite it. **Clear history…** deletes it. The history stays on your Mac, as before.

### Changed

- **Emails read like emails.** In an email app the cleanup lays the text out with the greeting, paragraphs and closing on their own lines, and turns spoken phrasing into written sentences, without adding anything you didn't say.

### Fixed

- Gmail with Google Workspace, whose window shows the company's name instead of "Gmail", wasn't recognized as email once you opened a conversation.
- With an organization, a dictation's counts could get lost when the connection closed, and the dictation was then missing from the team statistics.

## 0.4.1 — Pilot update

Scribe types straight into your app, and you can create an organization from diVoice.

### Added

- **Create an organization from the app:** in the setup window, **With my team › Create an organization…** generates the server's secret, opens the Deploy to Cloudflare button and makes you the first admin. It needs [diServer](https://github.com/tommasoseita/diServer) 0.5.0 or later. See [Setting up a team](docs/tutorials/setting-up-a-team.md).

### Changed

- The organization server is now [diServer](https://github.com/tommasoseita/diServer), shared with diMail, with its own repository, releases and documentation. Existing servers keep working unchanged.
- **Scribe's text goes straight into your app.** The overlay no longer shows it while it arrives: it says "Scribe is rewriting", and the finished text is inserted where you are typing.
- **The overlay disappears as soon as the text is in.** It no longer shows how long the dictation took; the menu bar menu still does.

## 0.4.0 — Pilot

Organizations, and a new Scribe.

### Added

- **Organizations:** a self-hosted server on Cloudflare Workers that holds the AI keys and the models for a team. Members join with an invite link, with no setup of their own. See [Organizations](docs/organizations.md).
- **Invites:** team links, email invites limited to given addresses, and personal links that also reconnect a member on a new Mac. The downloaded app recognizes its invite at the first launch and moves itself to Applications.
- **Admin panel:** provider keys (encrypted on the server, never shown again), models for everyone, invites, members and roles, the team dictionary, the leaderboard.
- **Team view:** words, time saved, speaking speed and day streak, from every Mac, with an optional leaderboard. Members can hide from the team. Statistics never include text.
- **Movable overlay:** drag it anywhere; the position is kept across restarts and screen changes. **Settings › General › Reset position** brings it back.
- **Scribe's text appears as it's written**, in the overlay card.
- `divoice-bench --scribe`: a quality bench for Scribe, and `--server` to measure through an organization's server.

### Changed

- **The product is now called diVoice**: the app, its windows and menus, the disk image and the invite pages. The bundle identifier, permissions, keys and data on your Mac are unchanged.
- **Scribe is now an editor.** Without a selection it rewrites what you dictated so it reads clearly, keeping its content, language, person and intent, and never carries out what it asks: a prompt for an AI stays a prompt. With a selection, your dictation still says how to change it.
- **Scribe defaults to Mistral Medium 3.5**, the best result on the editing bench, with the first word in about 0.4 s.
- **New look:** warm backgrounds, rounded cards, pill selectors, and a single orange accent for recording and errors, in light and dark mode. Settings has a sidebar.

### Fixed

- Scribe answers were cut off when a reasoning model used up the response length.

## 0.3.0 — Internal

Personal mode: diVoice works on its own with your API key.

### Added

- **Mistral and OpenAI** for transcription, cleanup and Scribe, with any model, chosen per step.
- **Verify:** tests each step with your key and model, with timings.
- **Hybrid transcription** (Mistral): streaming while you speak, plus the whole recording at release when it's more accurate.
- **Personal dictionary** with "heard as" forms, and **statistics** (words, time saved, words per minute, streak).
- **English interface** with Italian translation.
- `divoice-bench`: latency and accuracy with the app's own engine.

### Changed

- Cleanup prompts in English, with the transcript's language detected on the Mac: Italian quality unchanged, mixed Italian and English kept as spoken.
- OpenAI's fast processing is on by default for cleanup.
- Build numbers derive from the version (0.3.0 → 300).

### Fixed

- ⌘V, ⌘C, ⌘A and ⌘Z in text fields, including the API key field.
- The cleanup could translate the dictation into English; it now falls back to the raw transcript when the result looks translated.

## 0.2.1 and earlier — Internal

Internal builds for a single team, through a hosted backend: hold-to-dictate, cleanup per app category, Scribe, team dictionary, signed and notarized builds with automatic updates.
