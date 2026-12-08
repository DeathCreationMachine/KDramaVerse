# Unslop pass (v3 visual redesign)

Source: https://github.com/avivgerz-hue/unslop (the "Unslop" Marketplace action, v2.1.x, MIT). It is a **web** linter (JSX/TSX/HTML/Vue/Svelte/CSS/Tailwind; 72 rules, 7 pillars). It cannot parse SwiftUI or screenshots, so the rules were applied by hand to the SwiftUI code and checked on rendered CI screenshots. Contrast uses the same WCAG 2.1 maths (`contrast.py`, 18 pairs, 0 failing).

| Rule family | Finding in v2 | Fix in v3 |
|---|---|---|
| COLOR-001/010 generic gradient, gradient text | plum to rose background, rose gradient buttons, gradient "Plus" crown and year text | flat canvas; solid gold primary; no gradient text |
| COLOR-002 / SURFACE-003 neon glow, blur blobs | blurred rose circles on paywall, share cards, profile | removed (only the paywall teaser blur on locked content remains, which hides real data) |
| COLOR-011 uncontrolled accents | rose, lavender, gold, mint, sky | two roles: gold (brand, stars, actions), cinnabar (hearts, warnings) |
| LAYOUT-002/004 nested cards, excess rounding | cards in cards, 14-24pt radii, capsules everywhere | hairline rules instead of card soup; radii 3/4/6 (max 8) |
| LAYOUT-001/005 centered hero, 3-card clones | centered profile header and paywall, 2-up board tiles | left-aligned editorial headers, ruled lists |
| SURFACE-001 glass | translucent liquid-glass tab bar, `.ultraThinMaterial` composer | opaque ruled bars (`UIDesignRequiresCompatibility`), solid composer |
| SURFACE-004 icon badge clutter / COPY-009 emoji | SF Symbol on every tile, generated posters with crown/umbrella symbols, emoji list prefixes in cards | symbols only where they act (tabs, like, watch, bookmark); typographic posters; emoji removed from cards and share cards |
| SURFACE-005 raw shadows | poster shadows | none; 2pt canvas keyline on overlapping posters |
| TYPE-002/009/003 weight monotony, tracking, measure | system bold everywhere | Newsreader (OFL) display/reading, tracked uppercase eyebrows, tabular figures for numbers |
| TOKEN-001 hardcoded colours | hex literals in views | one `Theme` token set; old names kept as aliases |
| COPY-* | "Unlock the full K-drama experience" style claims kept short | unchanged feature copy; no new marketing claims |
