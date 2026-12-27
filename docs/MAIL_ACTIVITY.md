# Mail activity

Dashboard → Posta opens a dedicated activity view, grouped by recognized mail
application source, newest group first. Search matches source and notification
title only. Notification bodies are not part of this view, and titles render
as plain text. The source action is offered only when the existing desktop
notification feed identifies that exact current notification as actionable;
it never invents a mailbox URL or app command. An unavailable source is
explicitly marked. Dismissal and Clear Activity are session-local to Prizma's
mail view and never dismiss system notifications, mark messages read, delete
mail, or touch an external account. New notices with reused notification IDs
but different timestamps remain visible.

Privacy/presentation mode hides Mail activity and clears its search input;
private mode also excludes identified mail notices from the Dashboard Alerts
list. Neither mode changes the external mail app, notification daemon, or OS
notification history. The mail adapter works over the existing bounded desktop
feed only, with conservative source-name matching (Outlook, Thunderbird,
Gmail, Proton Mail, Spark Mail, Geary, Evolution, KMail and common Mail apps).
Notifications attributed only to a generic browser are not guessed to be email;
Proton VPN is not classified as Proton Mail.

This is **notification activity, not a full inbox**. The KDE notification
watcher and opt-in Windows desktop listener are reused. macOS does not expose a
supported external notification listener here and displays an honest empty
state. Existing notification access is not enabled automatically; Windows
users can open Notification History and opt into their OS listener there.
There are no mailbox credentials, app passwords, OAuth requests, network
operations, reading of message contents from servers or email-sending
features. A future inbox provider would need a separately authorized account
integration and explicit scopes.

The isolated UI fixture uses fake titles, grouped sources, a false-positive
VPN source, both actionable and non-actionable notices, local dismissal,
clear, reused IDs, private/presentation transitions and source action
verification. Native host smoke includes the Mail activity pane.

Gizlilik sınırı: bilinen posta kaynaklarının başlık, OTP, geçmiş satırı, masaüstü bildirim sayısı ve açma eylemi aynı saf `NoticePrivacy.js` sınıflandırıcısından geçer. Özel pano veya sunum etkinleştiğinde elde tutulan mail flash metni/kodu da temizlenir; genel arama filtresi sıfırlanır. Mail dışı bildirimler özel pano modunda kalabilir; sunumda tümü gizlenir. Eylem anında kaynak kimliği ve zaman damgası yeniden geçerli geçmişle eşleştirilir; eski satır veya silinmiş kayıt açılmaz. Bu bir inbox değildir.
