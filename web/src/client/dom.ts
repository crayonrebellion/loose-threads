type Child = Node | string | null | undefined | false;
type Props = Record<string, unknown> & { class?: string; key?: string };

const SVG = "http://www.w3.org/2000/svg";
const SVG_TAGS = new Set(["svg", "path", "text", "ellipse", "rect", "g"]);

/** Makes an element. A property that starts with "on" is an event handler. Text always stays text, also if it contains HTML. */
export function h(tag: string, props: Props = {}, ...children: (Child | Child[])[]): HTMLElement {
  const e = (SVG_TAGS.has(tag) ? document.createElementNS(SVG, tag) : document.createElement(tag)) as HTMLElement;
  for (const [name, value] of Object.entries(props)) {
    if (value === undefined || value === null || value === false) continue;
    if (name.startsWith("on")) e.addEventListener(name.slice(2), value as EventListener);
    else if (name === "key") e.dataset.key = String(value);
    else if (name === "value") (e as HTMLInputElement).value = String(value);
    else e.setAttribute(name, value === true ? "" : String(value));
  }
  for (const c of children.flat() as Child[]) if (c !== null && c !== undefined && c !== false) e.append(c);
  return e;
}

/** Replaces the content, and keeps the focus and the text that the player types at this moment. */
export function replace(root: HTMLElement, ...children: Child[]): void {
  const old = document.activeElement as HTMLInputElement | null;
  const key = old && root.contains(old) ? old.dataset.key : undefined;
  const typed = key && old instanceof HTMLInputElement ? { value: old.value, start: old.selectionStart, end: old.selectionEnd } : null;
  root.replaceChildren(...children.filter((c): c is Node | string => Boolean(c)));
  if (!key) return;
  const next = root.querySelector<HTMLInputElement>(`[data-key="${CSS.escape(key)}"]`);
  if (!next) return;
  if (typed) next.value = typed.value;
  next.focus({ preventScroll: true });
  if (typed) next.setSelectionRange(typed.start, typed.end);
}
