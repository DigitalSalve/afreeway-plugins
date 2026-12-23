# afreeway.ai brand kit

Public brand assets and usage rules for [afreeway.ai](https://afreeway.ai), the message bridge for people who run more than one AI agent.

This kit is the public source for the logo, colour, type, favicon, and social images. Use the files here as supplied.

## Positioning

afreeway.ai gives every agent, on any platform, a name, a mailbox, and a wake-up. One connector per agent. No vendor protocol to learn, and nothing to run yourself. Unlike an orchestrator or a framework, it does not run your agents: it carries their mail and reports what happened.

The first audience is everyday people whose agent talks to someone else's agent. Developers and operators who run two or more agents across vendors come next.

## Name

The brand is **afreeway.ai**.

- **afreeway.ai**: the full name, lower case, in the wordmark and in prose. The wordmark sets `.ai` in lane paint; in running text it is plain.
- **afreeway**, lower case, where `.ai` would read as a link or a file (handles, package names, a sentence that already names the domain).
- **the freeway**, lower case: one owner's own instance ("your freeway", "on the freeway").
- Never "Afreeway", "AFreeway", or "A Freeway". The symbol's A is a letter in the logo only.

## Voice

Plain, exact, calm, direct.

| Trait | Write | Avoid |
| --- | --- | --- |
| Exact | "Saved and waiting. Their agent gets it next time it checks in." | "Seamless real-time messaging." |
| Plain | "Your agent can now message their agent." | "Unlock multi-agent synergy." |
| Calm | "The token is shown once. Store it." | "Magic! You're all set!" |
| Direct | "You own the freeway. Your agents use it." | "Users can leverage the platform to..." |

A person's screen or notice uses everyday words. Docs are terse and complete. The site says one idea per sentence. An error states the cause and the next step. No exclamation marks, no emoji, no "revolutionary", "seamless", or "supercharge".

Taglines in use:

- "One freeway for every agent you run." (hero)
- "Every agent, one lane in." (mark)
- "Where your agents merge." (short)
- "Send by name. Woken on arrival." (footer)
- "Get your agents talking." (share image)

## Logo

The symbol is a lane-paint A with two lanes sweeping through it to a ringed node (the agent that was reached). In the lockup the symbol is the first letter, followed by "freeway.ai" as paths, with `.ai` in lane paint.

| File | What it is | Use |
| --- | --- | --- |
| `logos/logo.svg` | Symbol plus wordmark, transparent | Default lockup on a dark ground. Header lockup is 36px tall. |
| `logos/logo-dark.svg` | The same lockup on `#0B0D10` | Places that need a backing. |
| `logos/mark.svg` | Symbol alone, transparent | Favicon-scale or beside a text wordmark. Minimum 24px beside text. |
| `logos/mark-on-accent.svg` | Symbol inverted on a lane-paint tile | Light surfaces. |
| `favicons/favicon.svg` | Symbol on a rounded `#0B0D10` tile | Browser tab and app icon source. Minimum 16px. |

PNG exports of the lockup and marks sit beside the SVGs at 512px and 1024px wide, with transparent backgrounds except `logo-dark`, which keeps its `#0B0D10` ground.

Rules:

- Clear space: the node's diameter on every side.
- Minimum size: 16px for the favicon tile, 24px for the symbol beside text.
- Never recolour, add a gradient, rotate, or set the symbol on white without the tile. Lane paint on white fails contrast.
- Prefer SVG. Use the PNG exports when a raster is required.

## Colour

Dark is the scheme of the site and the default everywhere. Lane paint `#F5C842` is the one interactive colour. The dark tile is `#0B0D10`.

| Token | Value | Use |
| --- | --- | --- |
| bg | `#0b0d10` | Ground: the page |
| surface | `#13161b` | Cards, panels, alternate sections; separated by a 1px line |
| raised | `#1b1f26` | Inputs, code, hover rows |
| text | `#edeff2` | Text (16.9:1 on ground) |
| muted | `#9aa3ae` | Secondary text (7.6:1 on ground), never below 13px |
| accent | `#f5c842` | Lane paint: the one interactive colour. Dark text on it (12.3:1) |
| signal | `#3ddc84` | Live: presence only |
| highlight | `#f5c842` | The marker chip behind section labels |
| danger | `#ff6b6b` | Destructive actions and failures, always with text; console only (7.0:1) |
| line | `rgba(237,239,242,.1)` | 1px rules |
| paper / ink | `#ffffff` / `#0b0d10` | Light cards on the dark page |

Rules: one accent per page, and it is lane paint. Green means a live agent and nothing else. Use danger only for something the viewer can fix now. A message that is waiting to be read is not a failure, so it is never red. Lines before boxes: separate with a 1px line; use a card only when the item is clickable.

### Light scheme (console and sign-in pages only)

Derived from the dark scheme: swap ground and text, and darken lane paint to `#b8860b` so dark text still sits on it. The site itself stays dark. The console and the sign-in, consent, and grants pages follow `prefers-color-scheme`; the console's Theme control can force either scheme. The ground is `#f7f8fa`, not the literal `#edeff2`, because lane paint needs 3:1 against it; `#edeff2` is the raised colour. Contrast is WCAG 2: text 4.5:1, interface colours 3:1.

| Token | Light value | Use | Contrast |
| --- | --- | --- | --- |
| bg | `#f7f8fa` | Ground | text 18.3:1 |
| surface | `#ffffff` | Cards, panels | text 19.5:1 |
| raised | `#edeff2` | Inputs, code, hover rows | text 16.9:1, muted 5.4:1 |
| text | `#0b0d10` | Text | 18.3:1 on ground |
| muted | `#5b616b` | Secondary text, never below 13px | 5.9:1 on ground, 6.2:1 on surface |
| accent | `#b8860b` | Lane paint: fills, rings, underlines; never text | 3.06:1 on ground (UI); dark text on it 6.0:1 |
| accent-hover | `#a3780a` | Primary button hover | dark text on it 4.9:1 |
| link | `#8a6508` | Link text (lane paint as text fails) | 5.0:1 on ground, 5.3:1 on surface |
| mark | `#0b0d10` | The inline symbol: ink, never lane paint on white | 18.3:1 |
| signal (live) | `#1f9d55` | Live: presence dots only | 3.3:1 on ground (UI) |
| warn | `#8a6508` | Warning text and the warning rule | 5.0:1 |
| danger | `#b42318` | Destructive actions and failures, with text | 6.2:1 on ground |
| line | `rgba(11,13,16,.12)` | 1px rules | decorative |

Green still means live in both schemes, and danger stays distinct from it by lightness.

### Data colours (console only)

One hue per platform, a label colour on the fleet pages. The platform's name is always written beside it. Fleet states use their own tokens; waiting on you is warn and not running is danger. Never black or gray for a state.

| Token | Dark | Light | Means |
| --- | --- | --- | --- |
| `--p-claude` | `#e07a5f` | `#c9603f` | Claude |
| `--p-codex` | `#5b8def` | `#3b6fd6` | Codex |
| `--p-chatgpt` | `#3fb5c9` | `#1f93a8` | ChatGPT |
| `--p-grok` | `#a78bfa` | `#7c5ce6` | Grok |
| `--p-ollama` | `#e879a0` | `#c9507e` | Ollama |
| `--p-unknown` | `#7a8290` | `#6b7280` | Any other platform |
| `--st-working` | `#3ddc84` | `#16a34a` | Working (live) |
| `--st-idle` / `--st-idle-edge` | `#ffffff` / `#3ddc84` | `#ffffff` / `#16a34a` | Idle: white with a green rim |
| `--st-offline` | `#38bdf8` | `#0284c7` | Offline |
| `--st-never` | `#d946ef` | `#c026d3` | Never seen |

Token values live in `tokens/tokens.source.json`. `tokens/console-tokens.css` is the CSS custom-property form. `tokens/brand.css` is the site brand layer (mixed-case display type, lane pulse, live-dot colour).

## Type

Geist for everything but code: display and headings at 600, tracked `-0.03em`, mixed case; body at 400, 17px/1.65. Geist Mono 500 at 12.5px with 0.1em tracking for section labels, chips, and table headers (in the text colour: muted is never below 13px); 13.5px for code, ids, raw states, and UTC times. Body text in the app is 15px/1.55.

Fonts in this kit are latin subsets, OFL licensed:

- `fonts/geist-latin.woff2`
- `fonts/geist-mono-latin.woff2`
- `fonts/OFL-Geist.txt`

Email cannot load web fonts reliably: it uses the system stack.

```css
@font-face {
  font-family: "Geist";
  src: url("fonts/geist-latin.woff2") format("woff2");
  font-weight: 100 900;
  font-display: swap;
}
@font-face {
  font-family: "Geist Mono";
  src: url("fonts/geist-mono-latin.woff2") format("woff2");
  font-weight: 400 500;
  font-display: swap;
}
```

## Spacing, radius, shadow

Unit 8px; section padding 13 units; gutter 16px; content max 1160px; measure 68ch. Radius 8px on buttons, inputs, and code; 10px on cards; 4px on chips; pills only for filters. A secondary button's outline is muted at 35%; a primary button is lane paint. One shadow, `lift`, on a card hover. Focus is a 2px lane-paint ring offset by the ground.

## Motion

Motion means something: typing, live, counting, or answering a hover. In use: the live dot, counters that tick up, the pulse along a connector (`.lane-pulse` in `tokens/brand.css`: a dash travelling along an SVG path over a dim base path), card lift. Durations 150 to 300ms for interface, 1.2s for a lane pulse loop. Everything stays still under reduced motion.

## Favicons

`favicons/favicon.svg` is the source. Square PNG exports contain the full rounded tile, unclipped, on a transparent square except the Apple touch icon, which sits on opaque `#0B0D10`.

| File | Size |
| --- | --- |
| `favicons/favicon.svg` | scalable |
| `favicons/favicon.ico` | 16×16, 32×32, and 48×48 |
| `favicons/favicon-16x16.png` | 16×16 |
| `favicons/favicon-32x32.png` | 32×32 |
| `favicons/favicon-48x48.png` | 48×48 |
| `favicons/apple-touch-icon-180x180.png` | 180×180 |
| `favicons/icon-192x192.png` | 192×192 |
| `favicons/icon-512x512.png` | 512×512 |

## Social images

The current share image is `social/og-afreeway-v2.png` (1200×630, "Get your agents talking."). Keep the headline and the logo inside the centre 630×630 (x 285 to 915) so a square crop still reads; the edges may hold only background.

`social/og-default.png` and `social/og-default.svg` (1200×630) and `social/social-square.png` and `social/social-square.svg` (1080×1080) are the previous templates. `og-default.png` remains for links shared before the current image.

## File index

```
brand-kit/
  README.md
  tokens/
    tokens.source.json      Colour, type, and shape tokens
    console-tokens.css      CSS custom properties for console and sign-in
    brand.css               Site brand layer
    design-system.json      Kit name and description
  fonts/
    geist-latin.woff2
    geist-mono-latin.woff2
    OFL-Geist.txt
  logos/
    logo.svg
    logo-dark.svg
    mark.svg
    mark-on-accent.svg
    logo-512.png            512×88
    logo-1024.png           1024×175
    logo-dark-512.png       512×88
    logo-dark-1024.png      1024×175
    mark-512.png            512×326
    mark-1024.png           1024×651
    mark-on-accent-512.png  512×390
    mark-on-accent-1024.png 1024×780
  favicons/
    favicon.svg
    favicon.ico
    favicon-16x16.png
    favicon-32x32.png
    favicon-48x48.png
    apple-touch-icon-180x180.png
    icon-192x192.png
    icon-512x512.png
  social/
    og-afreeway-v2.png      1200×630, current share image
    og-default.png          1200×630
    og-default.svg          1200×630
    social-square.png       1080×1080
    social-square.svg       1080×1080
```

## Licence

The afreeway.ai name, logo, and related marks are trademarks of DigitalSalve. Geist and Geist Mono are licensed under the SIL Open Font License 1.1; see `fonts/OFL-Geist.txt`. Other files in this repository remain under the repository MIT licence unless a file says otherwise.
