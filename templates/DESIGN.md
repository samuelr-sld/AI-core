# Design

Later interface tasks read this file and do not browse for references again.

## Direction

[Two or three sentences. How it should feel, and for whom.]

## Non-negotiables

Every new or redesigned screen meets these. The worker reports each group as done, or names what does not apply. An exception needs the developer's approval.

### Interface

- **Focus:** enlarge the main feature of the screen. One emphasized primary action per view.
- **Words:** specific headlines. No filler badges and no redundant labels. Plain language on the main view, with technical detail in a details view, never removed.
- **Type:** no italics on random words. Monospace only for keys, payloads, code and ids. Balanced headline wrapping (`text-wrap: balance`). `tabular-nums` for numbers that change.
- **Colour:** one accent colour from the palette. Text contrast of 4.5:1 for body and 3:1 for large text.
- **Layout:** group with spacing, not boxes and dividers. Nested radius: inner = outer - padding. Align by eye where the maths looks wrong.
- **Consistency:** use the design system only. One icon set, with one stroke and one size scale. No embellishments.
- **States:** a loading state wherever something waits. Empty, error and offline states are designed too.

### Motion

- **Purpose:** animate only useful feedback. Motion never delays an action or breaks a test id.
- **Easing:** ease-out for entrances, ease-in-out for moves. No bounce on everyday interface.
- **Timing:** dropdowns 150 to 250 ms. List rows stagger by 30 ms, and details stagger as they settle. Exits are 20% shorter than entrances.
- **Press and confirm:** scale to 0.97 on press. Moving knobs stretch 12%. Pulse to confirm success.
- **Popovers:** start at scale 0.95, and enter from and exit to their trigger (`transform-origin`).
- **Dragging:** follow the pointer with no tween while held. Rubber-band past the bounds.
- **Changes:** overlap old and new states, with no blank frame. Use masks (`clip-path`) for reveals and colour changes. Icon swaps crossfade with a slight blur. Shared elements move between views, and objects move in arcs.
- **How:** CSS transitions and keyframes, plus the View Transitions API for shared elements. No animation library. Durations and easings are tokens.
- **Always:** honour `prefers-reduced-motion`, with no movement, only instant changes or opacity.

## References

From recent.design. Borrow ideas, never images, logos, fonts or code.

| Link | What to borrow |
|---|---|

## Tokens

| Token | Value | Use |
|---|---|---|

- Type: [families, sizes and weights]
- Colour: [solid colours only, with contrast checked]
- Spacing: [the scale]
- Motion: [durations and easing, and what happens with reduced motion]
- Icons: Phosphor, [weight]

## Screens

| Screen | Its job | Main action | States |
|---|---|---|---|
