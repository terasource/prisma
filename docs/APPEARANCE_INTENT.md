# Local appearance suggestions

In the launcher, enter an exact supported phrase, then select the suggestion to preview it. The original and proposed theme specimens appear side-by-side; **Apply** is separate from typing/selecting the suggestion. **Cancel** changes nothing, and **Undo** restores the previous look while it still matches the just-applied appearance. A changed appearance invalidates an open review or undo rather than silently replacing edits. The regular Appearance page remains the place for manual customization.

| Intent | Examples | Built-in theme |
| --- | --- | --- |
| Warmer | `daha sıcak yap`, `make it feel warmer` | Akşam |
| Darker | `daha koyu yap`, `make it darker` | Tayf |
| Calmer | `daha sakin yap`, `make it calmer` | Sade |
| Brighter | `daha aydınlık yap`, `make it brighter` | İnci |

The deterministic phrase table is finite (max 80 characters, entire phrase match after case/diacritic normalization). This is a simple offline preset recommendation, not a chat model or general instruction runner. There are no model calls, prompts sent anywhere, file access, shell actions, or unsupported Today/MCP claims. Safe mode, presentation mode and mirror surfaces cannot open or apply these suggestions. The intent page changes only the existing theme-owned appearance settings, preserving the user's dock layout and other unrelated settings. Closing it discards the pending review. Specimens are illustrative (static miniature of structure/colors, not a full-screen preview).
