# Prizma session history: remove one entry

In the clipboard pane, the selected card offers **Remove from Prizma history only**
(trash icon). With the search field focused, **Ctrl+Delete** removes the selected
result; ordinary Delete continues to edit the search field. The next result is
selected, or the previous one if the removed item was last. The search/filter
remains active and the pane stays open.

This applies only to opted-in Prizma session history (including KDE using the
Prizma history, rather than its default Klipper integration). Pinned entries can
also be explicitly removed. It never clears or changes the current system
clipboard, deletes a source file, sends anything, or changes external Klipper
history. The item is forgotten immediately, with no retained undo copy. A future
explicit clipboard read or new clipboard copy may collect the same content anew.
An expired/missing entry or blocked private/presentation mode rejects the action.
