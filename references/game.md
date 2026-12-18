# Game Style

**Contents**

- Sentence mechanics
- The four things this style requires that generic humanising removes
- What players reject: the banned list, and it is the hardest rule here
- The pattern verdicts
- The glossary
- Worked example

**Who reads it:** players aged 8 to 16, and adults who play or pay.

**Where it applies:** game screens, tutorials, patch notes, stores, and error messages.



**The one-line test:** would a player screenshot this and post it as an example of a studio talking
down to them?

⚠ **This style's strongest evidence is negative.** No published source sets a game-writing sentence cap.

Its best-known reading-level target comes from a fan wiki. Player feedback gives stronger evidence.
The rules below focus on what players reject.

## Sentence mechanics

| Mechanic | Value |
|---|---|
| Sentence cap — UI strings | **20 words** |
| Sentence cap — prose | **25 words** |
| Target average | 15 words |
| **Sentence-length variety** | **required** — vary it deliberately. This is the one mechanic where a flat cap is not the whole rule |
| Paragraph cap | **4 sentences** — a new player decides within minutes |
| Noun cluster cap | **3 words** |
| Voice | active. Patch notes phrase a change as **increased/reduced X to `<new>` from `<old>`** |
| Person | second person. Never mix *me/my* with *you/your* |
| Contractions | yes — *you'll*, *don't*, *it's*. Formality reads as distance here |
| Exclamation marks | sparingly, and only where something genuinely happened. Never in an error |
| Headings | sentence case, with proper-noun carve-outs for ability, item and zone names |
| Semicolons, dashes | discouraged, not banned — a house consistency preference at low weight |
| Quotes | straight, never curly |
| Reading level | ~6th grade, advisory. ⚠ Never a gate |

## The four things this style requires that generic humanising removes

1. **Bold is semantic in patch notes**, not decoration. The qualifying terms carry meaning and are
   bolded: **base**, **bonus**, **total**, **maximum**, **current**, **missing**. Stripping that bold
   changes what the line says.

2. **Bold mini-heading lists are the correct patch-note form.** A patch note *is* a list of labelled
   changes. The generic pattern that dislikes them is describing a different document.

3. **Writing about the previous version is the entire point.** A patch note exists to say what changed
   from what. The pattern is inverted here.

4. **In-fiction vocabulary outranks the banned-word list.** *unlock*, *harness*, *elevate*, *forge*
   are literal mechanics — "Unlock the floating island" is a game state, not marketing. These live in
   the repo glossary, and the glossary wins.
   The shape of false positive this style exists to stop is a plain-word rule firing on a real game
   state.

## What players reject: the banned list, and it is the hardest rule here

Corporate softening is decoded, not received. Every entry below is a documented failure, not a taste
judgement.

**Never write:**

- The most-downvoted comment in Reddit history used this phrase:
  <!-- t4063-game-pride-begin -->
  *"a sense of pride and accomplishment"*
  <!-- t4063-game-pride-end -->
  Guinness recorded over 683,000 downvotes.
- This wording reads as public-relations damage control:
  <!-- t4063-game-change-begin -->
  *"we understand <X> is never fun for anybody"*
  <!-- t4063-game-change-end -->
- This claim needs a concrete next step:
  <!-- t4063-game-feedback-begin -->
  *"we're listening to the feedback of players and the community"*
  <!-- t4063-game-feedback-end -->
- Avoid these claims about a price rise:
  <!-- t4063-game-value-begin -->
  *"adding more value"*, *"reinforce the value"*
  <!-- t4063-game-value-end -->
- This euphemism hides what happens to the game:
  <!-- t4063-game-sunset-begin -->
  *"sunsetting"*
  <!-- t4063-game-sunset-end -->
  Say what closes and what happens to player-owned items.
- This label carries distrust in player-facing copy:
  <!-- t4063-game-service-begin -->
  *"games as a service"*
  <!-- t4063-game-service-end -->
- Warm praise beside bad news. A statement about how great a team was, published alongside its
  redundancy, reads as an insult *because of the pairing*.

**The rule underneath all of them:** if a sentence exists to make a decision feel better rather than
to explain it, cut the sentence. State the decision, state the consequence, state what the player can
do. Players forgive a bad decision explained plainly far more readily than a good one dressed up.

## The pattern verdicts

**Keep, as written** — name-dropping · shallow `-ing` analysis · avoiding *is*/*are* · *not X but Y* ·
formulaic challenges and outlook · curly quotes · chatbot leftovers · guesses and knowledge-limit
disclaimers · overly agreeable tone · too many qualifiers · generic positive endings · pretending to
reveal a deeper truth · announcing the next point · a heading repeated in its first sentence ·
formulaic sayings · renaming the same thing · rejecting fake alternatives.

**Keep, strengthened:**

- **Sales language** — the hardest rule in this style. See the banned list above.

- **Filler phrases** — a new player decides within minutes. Every clause has to earn its place.

- **Fake-candid openings:** players read these as public-relations copy.
  <!-- t4063-game-candid-begin -->
  *"Look,"* *"Honestly?"* *"Here's the thing"*
  <!-- t4063-game-candid-end -->

- **Answering objections nobody raised:** this is the most-quoted example of the pattern.
  The price-rise example appears in the banned list above.

- **Renaming the same thing** — one name per mechanic, item, enemy and stat, always. In a game this
  is the glossary's main job.

**Re-weighted:**

| Pattern | How it changes here |
|---|---|
| Inflated claims | In-fiction stakes are the product. Ban claims about **the product's** importance, not about the boss guarding the island |
| Vague sources | Rarely applies. Where it does — "players reported" — give the concrete change instead |
| Forced groups of three | Stat triples are real |
| False *from X to Y* | Game ranges are usually real: "from level 1 to 60" |
| Em and en dashes | A house preference at low weight, not a style concern |
| Emoji | In-UI iconography is legitimate. Ban decorative emoji in prose |
| Hyphenated pairs | Keep the grammatical rule only |
| Forced punchlines | One dramatic fragment is in style. Ban rows of them |
| Overused AI words | Applies **minus the glossary** |

**Overridden** — bold text · bold mini-heading lists · writing about the previous version. See above.

## The glossary

`CONTEXT.md` carries every mechanic, item, zone, enemy and stat name with its exact capitalisation,
plus the in-fiction uses of otherwise-banned words.

**Never simplify out:** a stat, a number, a proper name, or the exact phrasing of a patch-note change.

## Worked example

**Before**

> ## Exciting New Update!
>
> We're thrilled to announce that we've been listening to the feedback of players and the community,
> and we're sunsetting the old arena to deliver a more rewarding experience. We understand change is
> never fun for anybody, but we're adding more value than ever!

**After**

> ## Patch 1.4 — the arena is closing
>
> The old arena is switching off on 30 September. Anything you earned there moves to your inventory
> automatically, and nothing is lost.
>
> - Duel rewards **increased** to 120 from 80.
> - Queue time **reduced** to 15s from 45s.
>
> We are closing it because two arenas split the queue and both felt empty.

What changed: four banned phrases gone; the euphemism replaced by what actually happens and **what
happens to what the player owns**; the change statements take the **increased/reduced to/from** form
with the qualifying terms **bolded**; and the reason is stated plainly instead of softened. Shorter,
and it tells the player more.
