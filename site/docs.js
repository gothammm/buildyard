// Copies an example or a whole page. Without scripts, the buttons are not there.
const done = (b, text) => navigator.clipboard.writeText(text).then(() => 'Copied', () => 'Not copied').then(word => {
  const was = b.dataset.was ??= b.textContent
  b.textContent = word
  clearTimeout(b.timer)
  b.timer = setTimeout(() => { b.textContent = was }, 1500)
})
for (const m of document.querySelectorAll('.menu')) m.onclick = e => { if (e.target.closest('a[href^="#"]')) m.open = false }
for (const b of document.querySelectorAll('.copy')) { b.hidden = false; b.onclick = () => done(b, b.nextElementSibling.textContent) }
for (const b of document.querySelectorAll('.copy-page')) {
  let text
  fetch(b.dataset.from).then(r => r.ok ? r.text() : Promise.reject()).then(t => { text = t; b.hidden = false; b.onclick = () => done(b, text) }, () => {})
}
