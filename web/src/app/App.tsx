// The shell (3b): the two-row header (ui/frame.tsx); the tab bar or left rail; the screen; and the
// sheets that can open over any screen (What goes up, conflicts, the toast, the storage error).
import { useEffect } from 'preact/hooks';
import { useApp, set, app } from './core';
import { useRoute, go, tabOf, routeFor, type Route } from './route';
import { t, Toast } from '../ui/parts';
import { TopBar, TabBar, type Tab } from '../ui/frame';
import { Tour } from '../screens/S01Tour';
import { Setup } from '../screens/S02Setup';
import { CaseWorkspace } from '../screens/S04Case';
import { RulePack } from '../screens/S11Pack';
import { TariffCard } from '../screens/S12Card';
import { More } from '../screens/S19More';
import { ModelScreen } from '../screens/S20Model';
import { WhatGoesUp, UpLog } from '../screens/S21Up';
import { Ledger } from '../screens/S22Ledger';
import { About } from '../screens/S23About';
import { Conflicts } from '../screens/Conflicts';

// Icon names come from shared/tables/icons.json (tools/icons.mjs makes ui/icons.gen.ts).
const TABS: Tab[] = [{ key: 'home', label: 'cases.title', icon: 'airplane_ticket' }, { key: 'more', label: 'tab.more', icon: 'more_horiz' }];

function ModelBar() {
  const s = useApp();
  if (s.gate.kind !== 'downloading') return null;
  return <div class="dlbar" role="status">{t('gate.bar', { pct: Math.round(s.gate.progress * 100) })}</div>;
}

const FULL = new Set(['tour', 'setup']);

function Screen({ r }: { r: Route }) {
  switch (r.name) {
    case 'tour': return <Tour />;
    case 'setup': return <Setup />;
    case 'home':
    case 'case': return <CaseWorkspace route={r} />;
    case 'rule-pack': return <RulePack />;
    case 'tariff-card': return <TariffCard id={r.id} />;
    case 'more': return <More sheet={r.q.get('sheet')} />;
    case 'model': return <ModelScreen />;
    case 'up': return <UpLog />;
    case 'ledger': return <Ledger />;
    case 'about': return <About />;
    case 'conflicts': return <Conflicts />;
    default: return <CaseWorkspace route={r} />;
  }
}

export function App() {
  const s = useApp();
  const r = useRoute();
  useEffect(() => {
    const to = routeFor({ hasWorkspace: !!s.snap.workspace, tourDone: s.prefs.tour_done, route: r.name });
    if (to) go(to, true);
  }, [s.snap.workspace, s.prefs.tour_done, r.name]);
  const full = FULL.has(r.name);
  return (
    <div class="shell">
      {!full && <TabBar tabs={TABS} current={tabOf(r.name)} />}
      <div class="main">
        <TopBar />
        <ModelBar />
        {s.storageError && <div class="dlbar err" role="alert">{t('common.storage_full')}</div>}
        <main class={full ? "content full-content" : "content"}>
          <Screen r={r} />
        </main>
      </div>
      {s.ask && <WhatGoesUp req={s.ask} />}
      {r.name !== 'conflicts' && s.conflicts.some((c) => c.change.state === 'conflict') && <Conflicts />}
      {s.toast && <Toast text={s.toast.text} action={s.toast.action} onAction={s.toast.onAction} onDone={() => set({ toast: null })} />}
    </div>
  );
}

export { app };
