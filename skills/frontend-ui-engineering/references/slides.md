# Slides

For pitch decks, demos, reviews and talks, as HTML. The house style applies. If the developer wants PowerPoint or Google Slides, use a tool made for that format.

1. Settle the audience, the goal, the length and the one thing they should remember.
2. Pick a structure: `slide-strategies "investor pitch"`.
3. Write one message per slide as its title, in a full sentence. `slide-copy "problem"` gives a pattern for the wording.
4. Pick a layout for each slide: `slide-layouts "metrics"`. Vary them, so the same layout does not appear three times in a row.
5. Take colours and type from `DESIGN.md`. If there is none, choose with `colors` and `fonts`.

## Building it

- One 16:9 container per slide, scaled to fit the window. Nothing scrolls or overflows.
- Arrow keys, space and visible buttons move between slides. Show the slide number, and announce the change to screen readers.
- Title 40 px or more and body 24 px or more on a 1920 x 1080 slide. Key numbers can be 96 px or more.
- Charts: use the project's chart library, or plain SVG for a simple one. Label the data directly and state the finding in the title.
- Motion: short fades only, and none with `prefers-reduced-motion`.

## Rules

- Never invent numbers, customers, quotes or logos. Mark missing facts clearly and list them for the developer.
- No invented urgency or scarcity, even if a wording pattern suggests it.
- Check every slide at 1920 x 1080 and at a laptop size before handing over.
