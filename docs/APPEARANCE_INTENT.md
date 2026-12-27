# Local appearance suggestions

In the launcher, enter an exact supported phrase, then select the suggestion to preview it. The original and proposed theme specimens appear side-by-side; **Apply** is separate from typing/selecting the suggestion. **Cancel** changes nothing, and **Undo** restores the previous look while it still matches the just-applied appearance. A changed appearance invalidates an open review or undo rather than silently replacing edits. The regular Appearance page remains the place for manual customization.

| Intent | Examples | Built-in theme |
| --- | --- | --- |
| Warmer | `daha sıcak yap`, `make it feel warmer` | Akşam |
| Darker | `daha koyu yap`, `make it darker` | Tayf |
| Calmer | `daha sakin yap`, `make it calmer` | Sade |
| Brighter | `daha aydınlık yap`, `make it brighter` | İnci |

The deterministic phrase table is finite (max 80 characters, entire phrase match after case/diacritic normalization). This is a simple offline preset recommendation, not a chat model or general instruction runner. There are no model calls, prompts sent anywhere, file access or shell actions. Safe mode, presentation mode and mirror surfaces cannot open or apply these suggestions. Theme intents change only the existing theme-owned appearance settings, preserving the user's dock layout and other unrelated settings. Closing it discards the pending review. Specimens are illustrative (static miniature of structure/colors, not a full-screen preview).


## Local Today placement

The launcher also recognizes a separate exact local vocabulary:

- `Günümü sağa ekle` / `add today to the right`
- `Günümü sola ekle` / `add today to the left`
- `Günümü kapat` / `turn off today`

There are a few explicit equivalents in the finite table, but no compound
phrases, guessed intent, model inference, arbitrary commands or external
agent routes to Today. The existing local preview shows static before/after
miniatures, with no agenda, media, task or other personal data read for the
preview. It does not open the board.

Apply writes only the validated three-valued machine-local board Today side;
Cancel writes nothing, and Undo restores the prior side if unchanged since
Apply. Same-side requests are no-ops, stale reviews cannot write, and the
setting is blocked in safe/private/presentation mode, mirror or sample-only
views. When a real board is already open, it responds to the preference;
the Today rail remains hidden below the board's existing 640 px threshold.
The external review interface still accepts only built-in theme IDs, not
Today sides or commands.
