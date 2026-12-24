#include "prompt_focus_policy.h"

int main()
{
    PromptFocusPolicy policy;
    int history = 0, popups = 0;
    bool historyFirst = true;
    auto event = [&](bool approval, bool fresh = true) {
        const auto oldHistory = history;
        policy.dispatch(approval, fresh, [&] { ++history; }, [&] {
            historyFirst = historyFirst && history == oldHistory + 1;
            ++popups;
        });
    };

    event(false); // Digest default: record completion without a popup.
    event(true);
    event(true, false);
    if (history != 3 || popups != 1)
        return 1;

    policy.completionPopups = true;
    policy.quiet = true;
    policy.focusAllowApprovals = false;
    event(true);
    event(false);
    if (history != 5 || popups != 1)
        return 2;

    policy.focusAllowCompletions = true;
    event(false);
    event(true);
    if (history != 7 || popups != 2)
        return 3;

    policy.quiet = false;
    event(false);
    event(true);
    return historyFirst && history == 9 && popups == 4 ? 0 : 4;
}
