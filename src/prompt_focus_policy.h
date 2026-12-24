#pragma once

struct PromptFocusPolicy
{
    bool quiet = false;
    bool completionPopups = false;
    bool focusAllowApprovals = true;
    bool focusAllowCompletions = false;

    bool allowsPopup(bool approval) const
    {
        return quiet ? (approval ? focusAllowApprovals : focusAllowCompletions)
                     : (approval || completionPopups);
    }

    template<class SaveHistory, class SendPopup>
    void dispatch(bool approval, bool fresh, SaveHistory saveHistory, SendPopup sendPopup) const
    {
        const bool showPopup = fresh && allowsPopup(approval);
        saveHistory();
        if (showPopup)
            sendPopup();
    }
};
