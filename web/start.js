// Browsers let only JavaScript start WebAssembly. This starts page.wasm and passes its calls on to the browser. It knows nothing
// of the pages: what they do is in `browser/`, in Blood. A value goes to Blood as its place in `held`, until the event is over.
// The program has the version of this file in its address, so that browsers can keep it.
const held = [undefined, globalThis], keep = v => v == null ? 0 : held.push(v) - 1
const bytes = (at, long) => new Uint8Array(blood.memory.buffer, at, long), encoded = v => new TextEncoder().encode(held[v])
const text = (at, long) => new TextDecoder().decode(bytes(at, long)), all = (at, long) => [...new Uint32Array(blood.memory.buffer, at, long)].map(v => held[v])
function run(what, kept, event) {
  const before = held.length
  try { blood.page_run(what, keep(kept), keep(event)) } finally { held.length = before }
}
const { instance: { exports: blood } } = await WebAssembly.instantiateStreaming(fetch('/files/page.wasm' + new URL(import.meta.url).search), { env: {
  page_text: (at, long) => keep(text(at, long)),
  page_number: keep,
  page_get: (of, at, long) => keep(held[of][text(at, long)]),
  page_set: (of, at, long, to) => { held[of][text(at, long)] = held[to] },
  page_call: (of, at, long, given, count) => keep(held[of][text(at, long)](...all(given, count))),
  page_make: (at, long, given, count) => keep(new globalThis[text(at, long)](...all(given, count))),
  page_on: (what, kept) => { const k = held[kept]; return keep(event => run(what, k, event)) },
  page_is: v => +!!held[v],
  page_amount: v => Number(held[v]),
  page_long: v => encoded(v).length,
  page_read: (v, at, long) => bytes(at, long).set(encoded(v)),
} })
blood.__wasm_call_ctors?.()
run(0)
