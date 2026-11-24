// On a phone the tab bar hides while a text field has focus (tokens.css). Pressing a button would blur the field
// first, the tab bar would come back under the finger, and the tap would land on the tab bar instead of the button.
// So on a phone, pressing a button keeps the field's focus until the tap is done, then lets it go, as a tap would.
// Checked by the kit's tools/gates/tap_keyboard_gate.mjs on every app screen, and tests/e2e/tap-guard.spec.ts.
import { matches } from './theme';

const field = 'textarea, input:not([type=checkbox], [type=radio], [type=range], [type=file], [type=button], [type=submit])';

export function keepFieldFocus(event: Event) {
  if (matches('wide')) return;
  const target = event.target instanceof Element ? event.target : null;
  if (!target?.closest('button, [role=button]') || target.closest('.tabbar')) return;
  const held = document.activeElement;
  if (!(held instanceof HTMLElement) || !held.matches(field)) return;
  event.preventDefault();
  // After the click has run, the field lets go unless the app moved the focus on purpose.
  const release = () => setTimeout(() => { if (document.activeElement === held) held.blur(); }, 0);
  document.addEventListener('pointerup', release, { capture: true, once: true });
  document.addEventListener('pointercancel', release, { capture: true, once: true });
}

if (typeof document !== 'undefined') document.addEventListener('pointerdown', keepFieldFocus, true);
