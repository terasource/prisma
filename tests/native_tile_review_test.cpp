#include "native/tile_review_plan.h"
#include <cstdio>
#include <QtGlobal>
#include <limits>
#include <utility>

using namespace NativeTileReview;

int main()
{
    const auto check = [](bool ok, const char *message) { if (!ok) std::fprintf(stderr, "%s\n", message); return ok; };
    bool ok = true;
    const auto desktop = QUuid(QStringLiteral("{11111111-1111-4111-8111-111111111111}"));
    const auto otherDesktop = QUuid(QStringLiteral("{22222222-2222-4222-8222-222222222222}"));
    const Monitor monitor {"output-instance-7", 23, {-1920, 0, 0, 1080}, {-1920, 30, 0, 1050}, 144, 144, Evidence::Yes};
    const Window first {{17, 10, 20, 123, 1}, monitor.identity, desktop, {-1860, 60, -1200, 580},
                        Evidence::Yes, Evidence::Yes, Evidence::Yes, Evidence::Yes, State::Normal, Evidence::Yes};
    const Window second {{24, 10, 20, 123, 2}, monitor.identity, desktop, {-1120, 70, -500, 600},
                         Evidence::Yes, Evidence::Yes, Evidence::Yes, Evidence::Yes, State::Normal, Evidence::Yes};
    const Snapshot snapshot {9, desktop, monitor, {first, second}};
    const auto review = plan(snapshot, "halves", 16);
    ok &= check(review.has_value(), "known live identity / verified physical monitor / desktop produces review");
    if (!review) return 1;
    const auto &rows = review->placements;
    ok &= check(rows.size() == 2 && rows[0].identity == first.identity && rows[1].identity == second.identity,
                "selected order and exact instance identity preserved");
    ok &= check(rows[0].rollback == first.frame && rows[1].rollback == second.frame,
                "review includes original physical frame snapshot, not reconstructed geometry");
    ok &= check(rows[0].target == PixelRect{-1896,54,-972,1026} && rows[1].target == PixelRect{-948,54,-24,1026},
                "negative origin and 150% gap produce exact physical targets");
    ok &= check(matchesUnchangedReview(*review, snapshot), "same verified observations still match review");
    auto changed=snapshot;
    changed.windows[0].identity.lifetime=3;
    ok &= check(!matchesUnchangedReview(*review, changed), "reused HWND/PID/thread/start with new lifetime stale");
    changed=snapshot; changed.windows[0].identity.processStart=124;
    ok &= check(!matchesUnchangedReview(*review, changed), "reused PID with new process start stale");
    changed=snapshot; changed.trackerEpoch=10;
    ok &= check(!matchesUnchangedReview(*review, changed), "tracker reset invalidates review");
    changed=snapshot; changed.monitor.topologyEpoch=24;
    ok &= check(!matchesUnchangedReview(*review, changed), "output topology change invalidates review");
    changed=snapshot; changed.monitor.dpiX=192;
    ok &= check(!matchesUnchangedReview(*review, changed), "DPI change invalidates review");
    changed=snapshot; changed.monitor.workArea.top=40;
    ok &= check(!matchesUnchangedReview(*review, changed), "work area change invalidates review");
    changed=snapshot; changed.windows[0].frame.left+=1;
    ok &= check(!matchesUnchangedReview(*review, changed), "geometry change invalidates review");
    changed=snapshot; std::swap(changed.windows[0],changed.windows[1]);
    ok &= check(!matchesUnchangedReview(*review, changed), "different selection order invalidates review");
    auto forged=*review; forged.placements[0].target.left+=1;
    ok &= check(!matchesUnchangedReview(forged,snapshot), "modified plan is not an unchanged review");

    auto reject = [&](auto change, const char *message) { auto sample=snapshot; change(sample); ok &= check(!plan(sample,"halves",16),message); };
    reject([](auto &s){s.trackerEpoch=0;}, "unknown tracker epoch");
    reject([](auto &s){s.currentDesktop={};}, "unknown desktop");
    reject([&](auto &s){s.windows[0].desktop=otherDesktop;}, "another desktop");
    reject([](auto &s){s.windows[0].onCurrentDesktop=Evidence::Unknown;}, "current desktop query unknown");
    reject([](auto &s){s.windows[0].onCurrentDesktop=Evidence::No;}, "not current desktop");
    reject([](auto &s){s.windows[0].identity.lifetime=0;}, "unknown window lifetime");
    reject([](auto &s){s.windows[0].identity.processStart=0;}, "unknown process creation time");
    reject([](auto &s){s.windows[0].identity.threadId=0;}, "unknown window owning thread");
    reject([](auto &s){s.windows[1].identity=s.windows[0].identity;}, "duplicate window identity");
    reject([](auto &s){s.windows[1].identity.lifetime=s.windows[0].identity.lifetime;}, "duplicate lifetime ambiguous");
    reject([](auto &s){s.windows[1].identity.hwnd=s.windows[0].identity.hwnd;}, "two lifetime observations of same HWND ambiguous");
    reject([](auto &s){s.windows[0].visible=Evidence::Unknown;}, "visibility unknown");
    reject([](auto &s){s.windows[0].movable=Evidence::No;}, "not movable");
    reject([](auto &s){s.windows[0].resizable=Evidence::Unknown;}, "resize support unknown");
    reject([](auto &s){s.windows[0].state=State::Maximized;}, "maximized window excluded");
    reject([](auto &s){s.windows[0].state=State::Unknown;}, "unknown window state excluded");
    reject([](auto &s){s.windows[0].monitor="different-instance";}, "other monitor excluded");
    reject([](auto &s){s.monitor.physicalCoordinates=Evidence::Unknown;}, "unverified coordinate space excluded");
    reject([](auto &s){s.monitor.identity.clear();}, "unknown output identity excluded");
    reject([](auto &s){s.monitor.topologyEpoch=0;}, "unknown topology excluded");
    reject([](auto &s){s.monitor.dpiX=0;}, "unknown DPI excluded");
    reject([](auto &s){s.monitor.workArea.left-=1;}, "work area outside monitor bounds excluded");
    reject([](auto &s){s.windows[0].physicalFrame=Evidence::Unknown;}, "unverified frame coordinate space excluded");
    reject([](auto &s){s.windows[0].frame.right=s.windows[0].frame.left;}, "invalid rollback rectangle excluded");
    reject([](auto &s){s.windows[0].frame.left=-2500;}, "spanning/outside monitor window excluded");
    reject([](auto &s){s.monitor.bounds.right=std::numeric_limits<qint64>::max();}, "oversized coordinate excluded safely");
    reject([](auto &s){s.windows.pop_back();}, "preset cardinality mismatch");
    ok &= check(!plan(snapshot,"halves",33) && !plan(snapshot,"other",16), "unsupported gap or preset rejected");

    auto tiny=snapshot; tiny.monitor.bounds=tiny.monitor.workArea={0,0,300,150};
    for (auto &w : tiny.windows) w.frame={10,10,100,100};
    ok &= check(!plan(tiny,"halves",0), "physical minimum dimensions scale with DPI");
    auto four=snapshot;
    auto third=first; third.identity.hwnd=31; third.identity.lifetime=3;
    auto fourth=first; fourth.identity.hwnd=40; fourth.identity.lifetime=4;
    four.windows.append(third); four.windows.append(fourth);
    four.monitor.bounds.right=-1; four.monitor.bounds.bottom=1079;
    four.monitor.workArea.right=-1; four.monitor.workArea.bottom=1049;
    const auto grid=plan(four,"grid",0);
    ok &= check(grid && grid->placements.size()==4, "odd physical work area grid");
    if (grid) {
        const auto &r=grid->placements;
        ok &= check(r[0].target.right==r[1].target.left && r[0].target.bottom==r[2].target.top
                    && r[3].target.right==-1 && r[3].target.bottom==1049, "grid without gaps shares exact edges, no lost last pixel");
    }
    const QMap<QString,int> presets{{"halves",2},{"stacked",2},{"wide",2},{"thirds",3},{"main",3},{"grid",4}};
    for (const auto &entry : presets.asKeyValueRange()) {
        auto sample = four;
        sample.windows.resize(entry.second);
        sample.monitor.dpiX=96; sample.monitor.dpiY=96;
        const auto native=plan(sample,entry.first,16);
        const QRect logical(-1920,30,1919,1019);
        const auto preview=NativeTilePreset::preview(logical,entry.first,16).value("rows").toList();
        ok &= check(native && native->placements.size()==preview.size(), "all six preset cardinalities agree at 100%");
        if (!native || native->placements.size()!=preview.size()) continue;
        for (qsizetype i=0; i<preview.size(); ++i) {
            const auto p=preview[i].toMap();
            const auto &r=native->placements[i].target;
            ok &= check(r.left==logical.x()+qRound64(p.value("x").toDouble()*logical.width())
                && r.top==logical.y()+qRound64(p.value("y").toDouble()*logical.height())
                && r.right-r.left==qRound64(p.value("width").toDouble()*logical.width())
                && r.bottom-r.top==qRound64(p.value("height").toDouble()*logical.height()),
                "physical plan agrees with existing logical example geometry at 100%");
        }
    }
    if (ok) std::puts("PASS: native tile review identity, context, DPI, presets and stale geometry");
    return ok ? 0 : 1;
}
